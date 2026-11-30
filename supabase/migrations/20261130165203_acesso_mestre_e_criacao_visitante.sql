-- Visitantes usam uma identidade da sessão para manter a sala no navegador.
-- O limite compartilhado restringe novas tentativas mesmo quando a identidade é recriada.
create table mesa.tentativas_visitantes (
    unico boolean primary key default true check(unico),
    inicio timestamptz not null,
    falhas integer not null check(falhas between 0 and 30)
);
alter table mesa.tentativas_visitantes enable row level security;
revoke all on mesa.tentativas_visitantes from public,anon,authenticated;
insert into mesa.tentativas_visitantes(inicio,falhas) values(clock_timestamp(),0);
create or replace function public.mesa_codigos(p_acao text,p_codigo text default null,p_rotulo text default null,p_id uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
    if not (mesa.conta_permanente() and rpg9.eh_administrador()) then
        raise exception 'Só a administração pode gerenciar códigos de criação.';
    end if;
    case p_acao
      when 'cadastrar' then
        if coalesce(char_length(btrim(p_codigo)),0) not between 4 and 80 then
            raise exception 'Defina um código de 4 a 80 caracteres.';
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

create or replace function public.mesa_criar_sala(p_modo text,p_nome_sala text,p_nome_jogador text,p_codigo text,p_solicitacao uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    ator uuid := auth.uid();
    gestor boolean := rpg9.eh_administrador();
    espera integer;
    sala public.salas;
    resultado jsonb;
    codigo_aceito boolean := false;
    visitante boolean;
    controle mesa.tentativas_visitantes;
    agora timestamptz;
begin
    if ator is null then raise exception 'Inicie uma sessão para criar a sala.'; end if;
    visitante := coalesce((auth.jwt()->>'is_anonymous')::boolean,false) and exists (
        select from auth.users where id=ator and is_anonymous
    );
    if not visitante and not mesa.conta_permanente() then
        raise exception 'Inicie uma sessão para criar a sala.';
    end if;
    gestor := gestor and not visitante;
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
        if visitante then
            select * into strict controle from mesa.tentativas_visitantes where unico for update;
            agora := clock_timestamp();
            espera := ceil(extract(epoch from controle.inicio+interval '15 minutes'-agora))::integer;
            if espera<=0 then
                update mesa.tentativas_visitantes set inicio=agora,falhas=0 where unico;
            elsif controle.falhas>=30 then
                return jsonb_build_object('erro','limite','espera',espera);
            end if;
        end if;
        if coalesce(char_length(btrim(p_codigo)),0) between 4 and 80 then
            update mesa.codigos_sala set usado_em=now()
            where hash=mesa.hash_codigo(p_codigo) and usado_em is null and revogado_em is null;
            codigo_aceito := found;
        end if;
        if not codigo_aceito then
            if visitante then update mesa.tentativas_visitantes set falhas=falhas+1 where unico; end if;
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
