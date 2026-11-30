-- As contas de visitante continuam com acesso às mesas em que já participavam.
create function mesa.conta_permanente() returns boolean
language sql stable set search_path = '' as $$
    select coalesce((auth.jwt()->>'is_anonymous')::boolean = false,false) and exists (
        select from auth.users where id=auth.uid() and not is_anonymous and email_confirmed_at is not null
    );
$$;

create index if not exists participantes_por_usuario on public.participantes(usuario_id,sala_id);

create function public.mesa_perfil() returns jsonb
language sql stable security definer set search_path = '' as $$
    select jsonb_build_object(
        'conta',mesa.conta_permanente(),
        'legado',coalesce((select is_anonymous from auth.users where id=auth.uid()),false),
        'administrador',mesa.conta_permanente() and rpg9.eh_administrador(),
        'ativacao_pendente',mesa.conta_permanente() and exists (
            select from rpg9.administracao where dono is null and ativacao_hash is not null
        ),
        'tem_dados',exists(select from public.participantes where usuario_id=auth.uid())
            or exists(select from rpg9.banco_cartas where dono_id=auth.uid() and dados is not null)
            or rpg9.eh_administrador()
    );
$$;

-- Uma conversão de visitante por vez. A conta é vinculada pelo serviço de autenticação.
create table mesa.cadastros (
    usuario_id uuid primary key references auth.users(id) on delete cascade,
    reserva uuid not null,
    expira_em timestamptz not null
);
alter table mesa.cadastros enable row level security;

create function public.mesa_reservar_cadastro(p_usuario uuid,p_reserva uuid,p_liberar boolean)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
    if p_liberar then
        delete from mesa.cadastros where usuario_id=p_usuario and reserva=p_reserva;
    else
        insert into mesa.cadastros(usuario_id,reserva,expira_em)
        select id,p_reserva,now()+interval '2 minutes' from auth.users where id=p_usuario and is_anonymous
        on conflict(usuario_id) do update set reserva=excluded.reserva,expira_em=excluded.expira_em
        where mesa.cadastros.expira_em<=now();
    end if;
    return found;
end;
$$;

create table mesa.segredo_codigos (
    unico boolean primary key default true check(unico),
    chave bytea not null default extensions.gen_random_bytes(32)
);
insert into mesa.segredo_codigos default values;
alter table mesa.segredo_codigos enable row level security;

create function mesa.hash_codigo(p_codigo text) returns bytea
language sql stable strict set search_path = '' as $$
    select extensions.hmac(convert_to(btrim(p_codigo),'UTF8'),chave,'sha256') from mesa.segredo_codigos;
$$;

create table mesa.codigos_sala (
    id uuid primary key default gen_random_uuid(),
    hash bytea not null unique,
    rotulo text not null check (char_length(rotulo) between 1 and 80),
    criado_em timestamptz not null default now(),
    usado_em timestamptz,
    revogado_em timestamptz
);
alter table mesa.codigos_sala enable row level security;

create table mesa.criacoes (
    usuario_id uuid not null references auth.users(id) on delete cascade,
    solicitacao uuid not null,
    sala_id uuid not null references public.salas(id) on delete cascade,
    primary key(usuario_id,solicitacao)
);
create index criacoes_por_sala on mesa.criacoes(sala_id);
alter table mesa.criacoes enable row level security;

create table mesa.tentativas (
    usuario_id uuid not null references auth.users(id) on delete cascade,
    operacao text not null,
    inicio timestamptz not null,
    falhas smallint not null,
    bloqueado_ate timestamptz,
    primary key(usuario_id,operacao)
);
alter table mesa.tentativas enable row level security;

create function mesa.espera(p_operacao text) returns integer
language sql volatile set search_path = '' as $$
    select coalesce((select greatest(0,ceil(extract(epoch from bloqueado_ate-clock_timestamp()))::int)
        from mesa.tentativas where usuario_id=auth.uid() and operacao=p_operacao),0);
$$;

create function mesa.registrar_falha(p_operacao text) returns integer
language plpgsql set search_path = '' as $$
declare
    agora timestamptz := clock_timestamp();
    atual mesa.tentativas;
begin
    select * into atual from mesa.tentativas where usuario_id=auth.uid() and operacao=p_operacao;
    if atual.inicio is null or atual.inicio<=agora-interval '15 minutes' or atual.bloqueado_ate<=agora then
        atual.inicio := agora;
        atual.falhas := 0;
    end if;
    atual.falhas := atual.falhas+1;
    atual.bloqueado_ate := case when atual.falhas>=5 then agora+interval '15 minutes' end;
    insert into mesa.tentativas values(auth.uid(),p_operacao,atual.inicio,atual.falhas,atual.bloqueado_ate)
    on conflict(usuario_id,operacao) do update
        set inicio=excluded.inicio,falhas=excluded.falhas,bloqueado_ate=excluded.bloqueado_ate;
    return case when atual.bloqueado_ate is null then 0 else 900 end;
end;
$$;

create function public.mesa_codigos(p_acao text,p_codigo text default null,p_rotulo text default null,p_id uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
    if not (mesa.conta_permanente() and rpg9.eh_administrador()) then
        raise exception 'Só a administração pode gerenciar códigos de criação.';
    end if;
    case p_acao
      when 'cadastrar' then
        if coalesce(char_length(btrim(p_codigo)),0) not between 10 and 80 then
            raise exception 'Defina um código de 10 a 80 caracteres.';
        end if;
        insert into mesa.codigos_sala(hash,rotulo)
        values(mesa.hash_codigo(p_codigo),coalesce(nullif(btrim(p_rotulo),''),'Código sem rótulo'))
        on conflict(hash) do nothing;
        if not found then raise exception 'Esse código já foi cadastrado. Escolha outro.'; end if;
      when 'revogar' then
        update mesa.codigos_sala set revogado_em=now() where id=p_id and usado_em is null and revogado_em is null;
        if not found then raise exception 'O código já foi usado, revogado ou removido.'; end if;
      when 'listar' then null;
      else raise exception 'Operação de códigos desconhecida.';
    end case;
    return coalesce((select jsonb_agg(to_jsonb(c)-'hash' order by c.criado_em desc) from mesa.codigos_sala c),'[]'::jsonb);
end;
$$;

create function public.mesa_criar_sala(p_modo text,p_nome_sala text,p_nome_jogador text,p_codigo text,p_solicitacao uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    ator uuid := auth.uid();
    gestor boolean := rpg9.eh_administrador();
    espera integer;
    sala public.salas;
    resultado jsonb;
    codigo_aceito boolean := false;
begin
    if not mesa.conta_permanente() then raise exception 'Entre com seu usuário e senha para criar uma sala.'; end if;
    if p_modo is null or p_modo not in ('rpg9','gurps','generico') or p_solicitacao is null
        or coalesce(char_length(btrim(p_nome_sala)),0) not between 1 and 80
        or coalesce(char_length(btrim(p_nome_jogador)),0) not between 1 and 40 then
        raise exception 'Confira os nomes e o modo da sala.';
    end if;

    perform pg_advisory_xact_lock(hashtextextended('criacao:'||ator::text,0));
    select s.* into sala from public.salas s join mesa.criacoes c on c.sala_id=s.id
        where c.usuario_id=ator and c.solicitacao=p_solicitacao and s.mestre_id=ator;
    if found then
        return jsonb_build_object('id',sala.id,'nome',sala.nome,'modo',sala.modo,
            'mestre_id',ator,'papel','mestre','codigo_convite',sala.codigo_convite);
    end if;

    if not gestor then
        espera := mesa.espera('criacao');
        if espera>0 then return jsonb_build_object('erro','limite','espera',espera); end if;
        if coalesce(char_length(btrim(p_codigo)),0) between 10 and 80 then
            update mesa.codigos_sala set usado_em=now()
            where hash=mesa.hash_codigo(p_codigo) and usado_em is null and revogado_em is null;
            codigo_aceito := found;
        end if;
        if not codigo_aceito then
            -- O retorno estruturado mantém o contador mesmo quando nenhum código é aceito.
            espera := mesa.registrar_falha('criacao');
            return jsonb_build_object('erro',case when espera>0 then 'limite' else 'codigo' end,'espera',espera);
        end if;
        delete from mesa.tentativas where usuario_id=ator and operacao='criacao';
    end if;

    resultado := case p_modo
        when 'rpg9' then rpg9.criar_sala(p_nome_sala,p_nome_jogador)
        when 'gurps' then gurps.criar_sala(p_nome_sala,p_nome_jogador)
        else public.criar_sala(p_nome_sala,p_nome_jogador) || jsonb_build_object('modo','generico','papel','mestre')
    end;
    insert into mesa.criacoes values(ator,p_solicitacao,(resultado->>'id')::uuid);
    return resultado;
end;
$$;

-- Os pontos de entrada antigos continuam disponíveis só para as rotinas internas de criação.
revoke execute on function public.criar_sala(text,text),public.criar_sala_rpg9(text,text),public.criar_sala_gurps(text,text),
    rpg9.criar_sala(text,text),gurps.criar_sala(text,text) from public,anon,authenticated;

alter function public.entrar_sala(text,text) set schema mesa;
revoke execute on function mesa.entrar_sala(text,text) from public,anon,authenticated;
create function public.entrar_sala(p_codigo_convite text,p_nome_jogador text) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
    if not mesa.conta_permanente() then raise exception 'Entre com seu usuário e senha para usar o convite.'; end if;
    return mesa.entrar_sala(p_codigo_convite,p_nome_jogador);
end;
$$;

create or replace function public.rpg9_ativar_administracao(p_codigo text) returns void
language plpgsql security definer set search_path = '' as $$
begin
    if not mesa.conta_permanente() then raise exception 'Entre com seu usuário e senha para ativar a administração.'; end if;
    perform rpg9.ativar_administracao(p_codigo);
end;
$$;

revoke execute on function rpg9.ativar_administracao(text) from public,anon,authenticated;
revoke all on mesa.segredo_codigos,mesa.codigos_sala,mesa.tentativas,mesa.criacoes,mesa.cadastros from public,anon,authenticated;
revoke execute on function mesa.hash_codigo(text),mesa.conta_permanente(),mesa.espera(text),mesa.registrar_falha(text),
    public.mesa_reservar_cadastro(uuid,uuid,boolean),public.mesa_criar_sala(text,text,text,text,uuid),
    public.mesa_perfil(),public.mesa_codigos(text,text,text,uuid),public.entrar_sala(text,text) from public,anon,authenticated;
grant execute on function public.mesa_reservar_cadastro(uuid,uuid,boolean) to service_role;
grant execute on function public.mesa_criar_sala(text,text,text,text,uuid),public.mesa_perfil(),
    public.mesa_codigos(text,text,text,uuid),public.entrar_sala(text,text) to authenticated;

drop policy if exists "Envio de eventos do piloto" on public.eventos;
revoke insert on public.eventos from anon;
-- O código temporário comprova que a pessoa ainda controla a identidade antiga.
create table mesa.transferencias (
    origem uuid primary key references auth.users(id) on delete cascade,
    hash bytea not null unique,
    expira_em timestamptz not null
);
alter table mesa.transferencias enable row level security;

create function public.mesa_preparar_transferencia() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
    codigo text := encode(extensions.gen_random_bytes(24),'hex');
    ate timestamptz := clock_timestamp()+interval '30 minutes';
begin
    if not exists(select from auth.users where id=auth.uid() and is_anonymous) then
        raise exception 'Abra esta opção no navegador com as salas antigas.';
    end if;
    insert into mesa.transferencias values(auth.uid(),sha256(convert_to(codigo,'UTF8')),ate)
    on conflict(origem) do update set hash=excluded.hash,expira_em=excluded.expira_em;
    return jsonb_build_object('codigo',codigo,'expira_em',ate);
end;
$$;

create function mesa.transferir_ids(p_ids uuid[],p_origem uuid,p_destino uuid) returns uuid[]
language sql immutable set search_path = '' as $$
    select array(select distinct case when id=p_origem then p_destino else id end from unnest(p_ids) x(id));
$$;

create function public.mesa_receber_transferencia(p_codigo text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
    destino uuid := auth.uid();
    v_origem uuid;
    mesa_antiga public.salas;
    existe_destino boolean;
    espera integer;
    movidas integer := 0;
    pendentes jsonb := '[]'::jsonb;
begin
    if not mesa.conta_permanente() then raise exception 'Entre na conta que deve receber as salas.'; end if;
    perform pg_advisory_xact_lock(hashtextextended('rpg-online:transferencia',0));
    espera := mesa.espera('transferencia');
    if espera>0 then return jsonb_build_object('erro','limite','espera',espera); end if;
    if coalesce(btrim(p_codigo),'') ~ '^[0-9a-f]{48}$' then
        select t.origem into v_origem from mesa.transferencias t join auth.users u on u.id=t.origem and u.is_anonymous
        where t.hash=sha256(convert_to(btrim(p_codigo),'UTF8')) and t.expira_em>clock_timestamp()
        for update of t,u;
    end if;
    if v_origem is null then
        espera := mesa.registrar_falha('transferencia');
        return jsonb_build_object('erro',case when espera>0 then 'limite' else 'codigo' end,'espera',espera);
    end if;

    for mesa_antiga in
        select s.* from public.salas s
        where exists(select from public.participantes p where p.sala_id=s.id and p.usuario_id=v_origem)
        order by s.id for update of s
    loop
        select exists(select from public.participantes where sala_id=mesa_antiga.id and usuario_id=destino) into existe_destino;
        if mesa_antiga.modo='rpg9' and (
            (select count(*) from rpg9.fichas where sala_id=mesa_antiga.id and dono_id in (v_origem,destino))>1
            or exists(select from rpg9.testes t where t.sala_id=mesa_antiga.id and t.situacao='aberto'
                and ((t.defensor_id=v_origem and destino=any(t.jogadores))
                    or (t.defensor_id=destino and v_origem=any(t.jogadores))
                    or (v_origem=any(t.jogadores) and destino=any(t.jogadores))))
        ) then
            pendentes := pendentes || to_jsonb(mesa_antiga.nome);
            continue;
        end if;

        if existe_destino then
            with anterior as (
                delete from public.participantes where sala_id=mesa_antiga.id and usuario_id=v_origem returning *
            )
            update public.participantes p
            set nome=case when mesa_antiga.mestre_id=v_origem then a.nome else p.nome end,
                chat_autorizado=p.chat_autorizado or a.chat_autorizado,
                dado_autorizado=p.dado_autorizado or a.dado_autorizado
            from anterior a where p.sala_id=mesa_antiga.id and p.usuario_id=destino;
        else
            update public.participantes set usuario_id=destino where sala_id=mesa_antiga.id and usuario_id=v_origem;
        end if;

        update public.salas set
            mestre_id=case when mestre_id=v_origem then destino else mestre_id end,
            turno_usuario=case when turno_usuario=v_origem then destino else turno_usuario end
        where id=mesa_antiga.id and (mestre_id=v_origem or turno_usuario=v_origem);
        update mesa.criacoes c set usuario_id=destino where c.sala_id=mesa_antiga.id and c.usuario_id=v_origem
          and not exists(select from mesa.criacoes d where d.usuario_id=destino and d.solicitacao=c.solicitacao);

        if mesa_antiga.modo='rpg9' then
            update rpg9.fichas set dono_id=destino,revisao=revisao+1 where sala_id=mesa_antiga.id and dono_id=v_origem;
            update rpg9.cartas set disponivel_para=mesa.transferir_ids(disponivel_para,v_origem,destino),revisao=revisao+1
                where sala_id=mesa_antiga.id and v_origem=any(disponivel_para);

            update rpg9.jogadas j set usuario_id=destino from rpg9.testes t
                where t.sala_id=mesa_antiga.id and t.id=j.teste_id and t.situacao='aberto' and j.usuario_id=v_origem
                  and not exists(select from rpg9.jogadas d where d.teste_id=j.teste_id and d.etapa=j.etapa
                    and d.lado=j.lado and d.usuario_id=destino);
            update rpg9.testes set jogadores=mesa.transferir_ids(jogadores,v_origem,destino),
                defensor_id=case when defensor_id=v_origem then destino else defensor_id end
            where sala_id=mesa_antiga.id and (v_origem=any(jogadores) or defensor_id=v_origem)
              and not (coalesce(defensor_id=v_origem and destino=any(jogadores),false)
                    or coalesce(defensor_id=destino and v_origem=any(jogadores),false));
        else
            if mesa_antiga.modo='gurps' then
                update gurps.fichas set dono_id=destino,revisao=revisao+1 where sala_id=mesa_antiga.id and dono_id=v_origem;
            else
                update mesa.fichas set dono_id=destino,revisao=revisao+1 where sala_id=mesa_antiga.id and dono_id=v_origem;
            end if;
            update mesa.acoes set jogadores=mesa.transferir_ids(jogadores,v_origem,destino), rolaram=mesa.transferir_ids(rolaram,v_origem,destino)
                where sala_id=mesa_antiga.id and (v_origem=any(jogadores) or v_origem=any(rolaram));
        end if;

        if not existe_destino then
            perform realtime.send('{}'::jsonb,'participantes_alterados','mesa-'||mesa_antiga.id::text,true);
        end if;
        if exists(select from rpg9.pinos where sala_id=mesa_antiga.id and visivel) then
            perform rpg9.notificar_cena(mesa_antiga.id);
        end if;
        movidas := movidas+1;
    end loop;
    update rpg9.banco_cartas set dono_id=destino where dono_id=v_origem;
    update rpg9.administracao set dono=destino where dono=v_origem;
    delete from mesa.transferencias where mesa.transferencias.origem=v_origem;
    delete from mesa.tentativas where usuario_id=destino and operacao='transferencia';
    return jsonb_build_object('salas',movidas,'pendentes',pendentes);
end;
$$;

revoke all on mesa.transferencias from public,anon,authenticated;
revoke execute on function mesa.transferir_ids(uuid[],uuid,uuid),
    public.mesa_preparar_transferencia(),public.mesa_receber_transferencia(text) from public,anon,authenticated;
grant execute on function public.mesa_preparar_transferencia(),public.mesa_receber_transferencia(text) to authenticated;
-- Exporta dados legíveis, com as mesmas permissões da mesa.
create function public.mesa_exportar_campanha(p_sala uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
    sala public.salas := rpg9.acesso(p_sala);
    mestre boolean := sala.mestre_id=auth.uid();
    fichas jsonb;
    sistema jsonb := '{}'::jsonb;
begin
    if sala.modo='rpg9' then
        select coalesce(jsonb_agg(to_jsonb(f)-'sala_id' || jsonb_build_object(
            'cartas',rpg9.cartas_da_ficha(p_sala,f.id,mestre)) order by lower(f.nome),f.id),'[]'::jsonb) into fichas
        from rpg9.fichas f where sala_id=p_sala and (mestre or dono_id=auth.uid() or tipo='modelo');

        sistema := jsonb_build_object('cartas',coalesce((
            select jsonb_agg(to_jsonb(c)-'sala_id' - case when mestre then array[]::text[] else array['disponivel_para'] end
                order by lower(c.nome),c.id)
            from rpg9.cartas c where c.sala_id=p_sala and (mestre or c.publica or auth.uid()=any(c.disponivel_para)
                or rpg9.entregue(p_sala,c.id))
        ),'[]'::jsonb));
        if mestre then
            sistema := sistema || jsonb_build_object(
                'tarefas',coalesce((select jsonb_agg(to_jsonb(t)-'sala_id' order by t.titulo,t.id) from rpg9.tarefas t where t.sala_id=p_sala),'[]'::jsonb),
                'testes',coalesce((select jsonb_agg((to_jsonb(t)-'sala_id') || jsonb_build_object(
                    'jogadas',coalesce((select jsonb_agg(to_jsonb(j)-'teste_id' order by j.etapa,j.lado,j.id)
                        from rpg9.jogadas j where j.teste_id=t.id),'[]'::jsonb)) order by t.created_at,t.id)
                    from rpg9.testes t where t.sala_id=p_sala),'[]'::jsonb),
                'entregas',coalesce((select jsonb_agg(to_jsonb(d)-'sala_id' order by d.carta_id,d.ficha_id)
                    from rpg9.destinos_carta d where d.sala_id=p_sala),'[]'::jsonb)
            );
        end if;
    else
        if sala.modo='gurps' then
            select coalesce(jsonb_agg(to_jsonb(f)-'sala_id' order by f.dados->>'nome',f.id),'[]'::jsonb)
            into fichas from gurps.fichas f where sala_id=p_sala and (mestre or dono_id=auth.uid());
        else
            select coalesce(jsonb_agg(to_jsonb(f)-'sala_id' order by lower(f.nome),f.id),'[]'::jsonb)
            into fichas from mesa.fichas f where sala_id=p_sala and (mestre or dono_id=auth.uid());
        end if;
        sistema := jsonb_build_object('acoes',coalesce((
            select jsonb_agg(to_jsonb(a)-'sala_id' order by a.criada_em,a.id) from mesa.acoes a
            where a.sala_id=p_sala and (mestre or (not a.modelo and auth.uid()=any(a.jogadores)))
        ),'[]'::jsonb));
    end if;

    return jsonb_build_object(
        'formato','rpg-online.campanha','versao',1,'exportado_em',statement_timestamp(), 'acesso',case when mestre then 'mestre' else 'jogador' end,
        'sala',to_jsonb(sala)-'codigo_convite',
        'mesa',(select to_jsonb(m)-'sala_id' from rpg9.mesas m where m.sala_id=p_sala),
        'sessoes',coalesce((select jsonb_agg(to_jsonb(s)-'sala_id' order by s.created_at,s.id)
            from rpg9.sessoes s where s.sala_id=p_sala),'[]'::jsonb),
        'participantes',coalesce((select jsonb_agg(to_jsonb(p)-'sala_id' order by p.nome)
            from public.participantes p where p.sala_id=p_sala and (mestre or p.usuario_id=auth.uid())),'[]'::jsonb),
        'efeitos',coalesce((select jsonb_agg(to_jsonb(e)-'sala_id' order by e.created_at,e.id)
            from rpg9.efeitos e where e.sala_id=p_sala),'[]'::jsonb),
        'fichas',fichas,
        'pinos',case when mestre then coalesce((
            select jsonb_agg(to_jsonb(p)-'sala_id' order by p.ficha_id) from rpg9.pinos p where p.sala_id=p_sala
        ),'[]'::jsonb) else rpg9.estado_cena(p_sala)->'pinos' end,
        'midias',coalesce((select jsonb_agg(jsonb_build_object('caminho',a.caminho,'ficha_id',a.ficha_id) order by a.caminho)
            from rpg9.midia a where a.sala_id=p_sala and a.estado='ativa' and (mestre or rpg9.pode_ler_midia(a.caminho))
        ),'[]'::jsonb)
    ) || sistema;
end;
$$;

create function public.mesa_exportar_cartas() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
    if auth.uid() is null then raise exception 'Entre na sua conta para exportar o banco.'; end if;
    return jsonb_build_object('formato','rpg-online.banco-cartas','versao',1,'exportado_em',statement_timestamp(),'cartas',
        coalesce((select jsonb_agg(jsonb_build_object('codigo',c.codigo,'compartilhada',c.compartilhar) || c.dados
            order by c.codigo) from rpg9.banco_cartas c where c.dono_id=auth.uid() and c.dados is not null),'[]'::jsonb));
end;
$$;

create index if not exists eventos_por_sala_ordem on public.eventos(sala,created_at,id);

revoke execute on function public.mesa_exportar_campanha(uuid),public.mesa_exportar_cartas() from public,anon,authenticated;
grant execute on function public.mesa_exportar_campanha(uuid),public.mesa_exportar_cartas() to authenticated;
