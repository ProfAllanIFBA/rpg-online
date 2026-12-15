-- Etapa 30. O modelo e a ligação à carta ficam privados. A delegação
-- não altera dono_id, a composição dos jogadores nem a conta do NPC.
create table rpg9.regras_invocacao (
    sala_id uuid not null references public.salas on delete cascade,
    carta_id uuid primary key,
    modelo_id uuid not null,
    especie text not null check (especie in ('Espírito','Familiar','Mercenário','Clone','Companheiro')),
    controle text not null check (controle in ('origem','mestre')),
    unidade text not null check (unidade in ('turnos','minutos')),
    quantidade int not null check (quantidade between 1 and 999999),
    ativa boolean not null,
    revisao int not null default 1,
    foreign key (sala_id,carta_id) references rpg9.cartas(sala_id,id) on delete cascade,
    foreign key (sala_id,modelo_id) references rpg9.fichas(sala_id,id) on delete cascade
);

-- Uma ordem por ação. Uma área com defesas gera várias ações para o
-- mesmo uso, mas todas compartilham a chave da proposta.
create table rpg9.invocacoes (
    acao_id uuid primary key references rpg9.acoes_cartas on delete cascade,
    sala_id uuid not null references public.salas on delete cascade,
    cena_id uuid not null references rpg9.cenas on delete cascade,
    chave uuid not null,
    regra rpg9.regras_invocacao not null,
    controlador uuid not null,
    ficha_id uuid unique references rpg9.fichas on delete cascade,
    inicio bigint, fim bigint,
    encerrada_em timestamptz, motivo text,
    revisao int not null default 1
);
create unique index invocacao_por_uso on rpg9.invocacoes(sala_id,chave) where ficha_id is not null;
create index invocacoes_vivas on rpg9.invocacoes(sala_id,cena_id) where encerrada_em is null and ficha_id is not null;
alter table rpg9.regras_invocacao enable row level security;
alter table rpg9.invocacoes enable row level security;
revoke all on rpg9.invocacoes,rpg9.regras_invocacao from public, anon, authenticated;

create function rpg9.delegada(s uuid,f uuid,u uuid) returns boolean
language sql stable set search_path='' as $$
    select exists(select from rpg9.invocacoes i join rpg9.elenco e using(sala_id,cena_id,ficha_id)
        where i.ficha_id=f and i.sala_id=s and i.cena_id=rpg9.cena_atual() and i.encerrada_em is null
        and i.controlador=u and e.participa and e.visivel and rpg9.participa_cena(s,u)
        and exists(select from public.participantes where sala_id=s and usuario_id=u))
$$;

create function rpg9.validar_invocacao(s public.salas, c uuid, f uuid, r rpg9.regras_invocacao, u uuid)
returns void language plpgsql set search_path='' as $$
begin
    if s.modo<>'rpg9' or s.id is distinct from r.sala_id or c is distinct from rpg9.cena_atual()
       or not exists(select from rpg9.cenas where sala_id=s.id and id=c and estado='aberta'
          and sessao_id is not distinct from rpg9.sessao_ativa(s.id))
       or not exists(select from rpg9.elenco where sala_id=s.id and cena_id=c and ficha_id=f and participa and visivel)
       or not exists(select from rpg9.fichas where sala_id=s.id and id=r.modelo_id and tipo='modelo' and modelo_tipo in ('npc','criatura'))
       or not exists(select from rpg9.regras_invocacao where carta_id=r.carta_id and sala_id=s.id and modelo_id=r.modelo_id and ativa)
       or not exists(select from public.participantes where sala_id=s.id and usuario_id=u
          and (u=s.mestre_id or rpg9.participa_cena(s.id,u))) then
        raise exception 'Confira a cena aberta, o pino visível, a autorização do modelo e o controlador da invocação.';
    end if;
end $$;

create function rpg9.criar_invocacao(a rpg9.acoes_cartas) returns void
language plpgsql set search_path='' as $$
declare
    s public.salas; i rpg9.invocacoes; r rpg9.regras_invocacao; m rpg9.fichas;
    id_novo uuid:=gen_random_uuid(); marco bigint; nome_novo text;
begin
    select * into strict s from public.salas where id=a.sala_id for update;
    select * into strict i from rpg9.invocacoes where acao_id=a.id for update;
    if exists(select from rpg9.invocacoes where sala_id=s.id and chave=i.chave and ficha_id is not null) then return; end if;
    r:=i.regra;
    if a.situacao<>'aplicada' or a.sessao_id is distinct from rpg9.sessao_ativa(s.id)
       or a.carta_id is distinct from r.carta_id or a.cena_id is distinct from i.cena_id then
        raise exception 'A resolução da invocação não pertence à sessão ativa.';
    end if;
    perform rpg9.validar_invocacao(s,i.cena_id,a.ficha_id,r,i.controlador);
    select * into strict m from rpg9.fichas where id=r.modelo_id and sala_id=s.id for share;
    select case r.unidade when 'turnos' then c.turno else t.minuto_narrativo end into strict marco
        from rpg9.cenas c join rpg9.mesas t using(sala_id) where c.id=i.cena_id;
    nome_novo:=left(m.nome,71)||' · '||left(id_novo::text,6);
    -- Notas do mestre, espólios, usos, efeitos e progresso não são herdados.
    insert into rpg9.fichas(id,sala_id,tipo,nome,nivel,atributos,atuais,forcas,pa,pa_turno,pa_turno_manual,
        formacao_confirmada,itens_livres,raca_id,arquetipo_id,afinidades,anatomia,modelo_tipo)
    values(id_novo,s.id,'npc',nome_novo,m.nivel,m.atributos,m.atuais,m.forcas,m.pa,m.pa_turno,m.pa_turno_manual,
        true,m.itens_livres,m.raca_id,m.arquetipo_id,m.afinidades,m.anatomia,m.modelo_tipo);
    update rpg9.invocacoes set ficha_id=id_novo,inicio=marco,fim=marco+r.quantidade where acao_id=a.id;
    insert into rpg9.elenco(sala_id,cena_id,ficha_id,x,y,participa,visivel)
        select sala_id,cena_id,id_novo,case when x>9000 then x-800 else x+800 end,
            greatest(0,least(10000,y+((select count(*)::int from rpg9.invocacoes where cena_id=i.cena_id
                and encerrada_em is null and ficha_id is not null)%6-1)*650)),true,true
        from rpg9.elenco where cena_id=i.cena_id and ficha_id=a.ficha_id;
    insert into rpg9.vinculos(sala_id,ficha_id,carta_id,no_monte,pronta_turno,estrutura_atual,desgaste,descartada,empunhada,quantidade,vinculo_obrigatorio)
        select sala_id,id_novo,carta_id,no_monte,greatest(0,pronta_turno-m.passo),estrutura_atual,desgaste,descartada,empunhada,quantidade,vinculo_obrigatorio
        from rpg9.vinculos where sala_id=s.id and ficha_id=m.id;
    insert into rpg9.comportamentos_npc(ficha_id,ativo,defesa,regras)
        select id_novo,ativo,defesa,regras from rpg9.comportamentos_npc where ficha_id=m.id;
    perform rpg9.conferir_cartas(s.id,id_novo);
    update rpg9.cenas set revisao=revisao+1 where id=i.cena_id;
    perform rpg9.publicar_dado(s.id,format('Invocação · %s entrou na cena · %s',nome_novo,r.especie));
    perform rpg9.notificar_cena(s.id);
end $$;

create function rpg9.invocar_no_desfecho() returns trigger
language plpgsql set search_path='' as $$
declare a rpg9.acoes_cartas; s public.salas; r rpg9.regras_invocacao; u uuid;
begin
    if tg_table_name='testes_direcionados' then
        if new.cancelado or new.resultado->'sucesso' is distinct from 'false'::jsonb then return null; end if;
        select x.* into a from rpg9.acoes_cartas x join rpg9.invocacoes i on i.acao_id=x.id
          where x.id=new.lote and x.sala_id=new.sala_id and x.cena_id=new.chat_id and x.consequencia?'resistencia';
        if found then perform rpg9.criar_invocacao(a); end if;
    elsif tg_op='INSERT' then
        select * into strict s from public.salas where id=new.sala_id;
        select * into strict r from rpg9.regras_invocacao where sala_id=s.id and carta_id=new.carta_id and ativa;
        select case when r.controle='mestre' then s.mestre_id else coalesce(f.dono_id,i.controlador,s.mestre_id) end into strict u
          from rpg9.fichas f left join rpg9.invocacoes i on i.ficha_id=f.id where f.id=new.ficha_id and f.sala_id=s.id;
        perform rpg9.validar_invocacao(s,new.cena_id,new.ficha_id,r,u);
        insert into rpg9.invocacoes(acao_id,sala_id,cena_id,chave,regra,controlador)
            values(new.id,s.id,new.cena_id,coalesce((new.dados->>'proposta_tatica')::uuid,new.id),r,u);
    elsif old.situacao='pendente' and new.situacao='aplicada' and not new.consequencia?'resistencia' then
        perform rpg9.criar_invocacao(new);
    end if;
    return null;
end $$;
create trigger invocar_no_desfecho after insert or update of situacao on rpg9.acoes_cartas
    for each row when (new.consequencia?'invocacao') execute function rpg9.invocar_no_desfecho();
create trigger invocar_na_falha after update of resolvido_em on rpg9.testes_direcionados
    for each row when (old.resolvido_em is null and new.resolvido_em is not null) execute function rpg9.invocar_no_desfecho();

create function rpg9.encerrar_invocacao(f uuid, causa text) returns void
language plpgsql set search_path='' as $$
declare i rpg9.invocacoes; anterior text:=current_setting('rpg9.cena',true); nome_publico text;
begin
    update rpg9.invocacoes set encerrada_em=now(),motivo=causa,revisao=revisao+1
        where ficha_id=f and encerrada_em is null returning * into i;
    if not found then return; end if;
    perform set_config('rpg9.cena',i.cena_id::text,true);
    select k.nome into nome_publico from rpg9.fichas k join rpg9.elenco e on e.ficha_id=k.id
        where e.cena_id=i.cena_id and k.id=f and e.visivel and e.participa;
    update rpg9.elenco set participa=false,visivel=false,reacao=false where ficha_id=f and cena_id=i.cena_id;
    update rpg9.cenas set revisao=revisao+1 where id=i.cena_id;
    update rpg9.acoes_cartas set situacao='dispensada',resolvida_em=now(),resolvida_por=auth.uid(),
        dados=dados||'{"invocacao_encerrada":true}'
        where cena_id=i.cena_id and situacao='pendente' and
        (ficha_id=f or alvejado_id=f or dados->>'pessoa_recarga'=f::text or dados->'alvos_taticos' ? f::text);
    update rpg9.testes_direcionados t set cancelado=true,resolvido_em=now(),resolvido_por=auth.uid()
        where t.chat_id=i.cena_id and t.resolvido_em is null and (t.ficha_id=f or exists(
            select from rpg9.acoes_cartas a where a.cena_id=i.cena_id and a.ficha_id=f
            and a.id=coalesce((t.regra->>'acao_origem')::uuid,t.lote)));
    perform rpg9.publicar_dado(i.sala_id,'Invocação encerrada · '||coalesce(nome_publico,'Entidade')||' · '||causa);
    perform rpg9.notificar_cena(i.sala_id);
    perform set_config('rpg9.cena',coalesce(anterior,''),true);
end $$;

create function rpg9.prazo_invocacao() returns trigger
language plpgsql set search_path='' as $$
declare i rpg9.invocacoes; causa text;
begin
    for i in select * from rpg9.invocacoes where sala_id=new.sala_id and ficha_id is not null and encerrada_em is null loop
        causa:=null;
        if tg_table_name='cenas' then
            if new.id<>i.cena_id then continue; end if;
            if new.estado='encerrada' then causa:='Cena encerrada';
            elsif (i.regra).unidade='turnos' and new.turno>=i.fim then causa:='Duração esgotada'; end if;
        else
            if new.sessao_ativa_id is distinct from old.sessao_ativa_id then causa:='Mudança de sessão';
            elsif (i.regra).unidade='minutos' and new.minuto_narrativo>=i.fim then causa:='Duração esgotada'; end if;
        end if;
        if causa is not null then perform rpg9.encerrar_invocacao(i.ficha_id,causa); end if;
    end loop;
    return null;
end $$;
create trigger prazo_invocacao after update of turno,estado on rpg9.cenas for each row
    when (old.turno<>new.turno or old.estado<>new.estado) execute function rpg9.prazo_invocacao();
create trigger prazo_invocacao after update of minuto_narrativo,sessao_ativa_id on rpg9.mesas for each row
    when (old.minuto_narrativo<>new.minuto_narrativo or old.sessao_ativa_id is distinct from new.sessao_ativa_id)
    execute function rpg9.prazo_invocacao();

-- Não se pode transformar uma entidade encerrada em um NPC permanente
-- pelo editor de elenco, nem levar o pino para outra cena.
create function rpg9.proteger_elenco_invocado() returns trigger
language plpgsql set search_path='' as $$
declare i rpg9.invocacoes;
begin
    select * into i from rpg9.invocacoes where ficha_id=new.ficha_id;
    if found then
        if tg_table_name='pinos' then raise exception 'Entidade vinculada à cena de origem.'; end if;
        if new.cena_id<>i.cena_id or new.participa<>(i.encerrada_em is null) then
            raise exception 'Use Invocações para encerrar a entidade na cena de origem.';
        end if;
    end if;
    return new;
end $$;
create trigger proteger_invocacao before insert or update of participa,ficha_id,cena_id on rpg9.elenco
    for each row execute function rpg9.proteger_elenco_invocado();
create trigger proteger_invocacao before insert or update of ficha_id on rpg9.pinos
    for each row execute function rpg9.proteger_elenco_invocado();

create function rpg9.operar_invocacao(s public.salas,c uuid,d jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare i rpg9.invocacoes; k uuid:=(d->>'carta_id')::uuid; m uuid:=(d->>'modelo_id')::uuid;
    u uuid:=(d->>'controlador')::uuid; rev int:=(d->>'revisao')::int;
begin
    if s.mestre_id is distinct from auth.uid() or not exists(select from rpg9.cenas where id=c and sala_id=s.id
        and estado='aberta' and sessao_id is not distinct from rpg9.sessao_ativa(s.id)
        and sessao_id is not distinct from (d->>'sessao_id')::uuid) then
        raise exception 'Somente o mestre da cena aberta pode gerir invocações.';
    end if;
    if d->>'op'='salvar' then
        if not exists(select from rpg9.fichas where id=m and sala_id=s.id and tipo='modelo' and modelo_tipo in ('npc','criatura'))
           or not exists(select from rpg9.cartas where id=k and sala_id=s.id and estrutural is null and not basica)
           or rev is distinct from coalesce((select revisao from rpg9.regras_invocacao where carta_id=k),0) then
            raise exception 'Confira a carta comum, o modelo da campanha e a versão da regra.';
        end if;
        insert into rpg9.regras_invocacao as r(sala_id,carta_id,modelo_id,especie,controle,unidade,quantidade,ativa)
            values(s.id,k,m,d->>'especie',d->>'controle',d->>'unidade',(d->>'quantidade')::int,(d->>'ativa')::boolean)
            on conflict(carta_id) do update set modelo_id=m,especie=excluded.especie,controle=excluded.controle,
                unidade=excluded.unidade,quantidade=excluded.quantidade,ativa=excluded.ativa,revisao=r.revisao+1;
        update rpg9.cartas set revisao=revisao+1 where id=k;
    else
        select * into i from rpg9.invocacoes where sala_id=s.id and cena_id=c and ficha_id=(d->>'ficha_id')::uuid for update;
        if not found then raise exception 'Entidade indisponível nesta cena.'; end if;
        if d->>'op'='encerrar' and i.encerrada_em is not null then return '{}'; end if;
        if i.encerrada_em is not null or rev is distinct from i.revisao then raise exception 'Atualize a entidade.'; end if;
        if d->>'op'='encerrar' then
            perform rpg9.encerrar_invocacao(i.ficha_id,'Decisão do mestre');
        elsif d->>'op'='controle' then
            if not exists(select from public.participantes where sala_id=s.id and usuario_id=u and
               (u=s.mestre_id or (rpg9.participa_cena(s.id,u) and exists(select from rpg9.elenco
                   where cena_id=c and ficha_id=i.ficha_id and participa and visivel)))) then
                raise exception 'Escolha um participante da cena e revele o pino.';
            end if;
            update rpg9.invocacoes set controlador=u,revisao=revisao+1 where acao_id=i.acao_id;
            update rpg9.fichas set revisao=revisao+1 where id=i.ficha_id;
            perform rpg9.notificar_cena(s.id);
        else raise exception 'Comando de invocação inválido.'; end if;
    end if;
    perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s.id::text,true);
    return '{}';
end $$;

create function rpg9.painel_invocacoes(s public.salas,c uuid) returns jsonb
language sql stable set search_path='' as $$
    select jsonb_build_object(
        'regras',case when s.mestre_id=auth.uid() then coalesce((select jsonb_agg(to_jsonb(r)-'sala_id')
            from rpg9.regras_invocacao r where r.sala_id=s.id),'[]') end,
        'ativas',coalesce((select jsonb_agg(jsonb_build_object('ficha_id',i.ficha_id,'fim',i.fim,
            'especie',(i.regra).especie,'unidade',(i.regra).unidade,'revisao',i.revisao,
            'controlador',i.controlador) order by i.ficha_id)
            from rpg9.invocacoes i where i.sala_id=s.id and i.cena_id=c and i.ficha_id is not null and i.encerrada_em is null
            and (s.mestre_id=auth.uid() or rpg9.delegada(s.id,i.ficha_id,auth.uid()))),'[]'))
$$;

revoke execute on function rpg9.delegada(uuid,uuid,uuid),
    rpg9.validar_invocacao(public.salas,uuid,uuid,rpg9.regras_invocacao,uuid),
    rpg9.criar_invocacao(rpg9.acoes_cartas),rpg9.invocar_no_desfecho(),rpg9.encerrar_invocacao(uuid,text),
    rpg9.prazo_invocacao(),rpg9.proteger_elenco_invocado(),rpg9.operar_invocacao(public.salas,uuid,jsonb),
    rpg9.painel_invocacoes(public.salas,uuid) from public,anon,authenticated;

-- Integração pontual, preservando assinaturas, privilégios e as demais
-- validações da versão 29. Divergência na base interrompe a migração.
create function pg_temp.integrar30(nome text,de text,para text) returns void
language plpgsql as $$
declare fonte text;
begin
    select pg_get_functiondef(oid) into strict fonte from pg_proc where pronamespace='rpg9'::regnamespace
        and proname=nome and (nome<>'usar_cartas_interno' or pronargs=9);
    if strpos(fonte,de)=0 then raise exception 'Integração divergente em %: %',nome,de; end if;
    execute replace(fonte,de,para);
end $$;
select pg_temp.integrar30('pedido_na_cena',$de$p_pedido in ('rpg9_dupla'$de$,
    $para$p_pedido in ('rpg9_invocacao','rpg9_dupla'$para$);
select pg_temp.integrar30('pedido_na_cena',$de$when 'rpg9_dupla' then$de$,
    $para$when 'rpg9_invocacao' then resultado:=rpg9.operar_invocacao(s,p_cena,p_dados);
      when 'rpg9_dupla' then$para$);
select pg_temp.integrar30('pedido_na_cena',$de$'duplas',rpg9.painel_duplas$de$,
    $para$'invocacoes',rpg9.painel_invocacoes(s,p_cena),'duplas',rpg9.painel_duplas$para$);
select pg_temp.integrar30('ficha_na_cena',$de$select case when rpg9.cena_atual()$de$,
    $para$select case when exists(select from rpg9.invocacoes i where i.ficha_id=p_ficha
        and (i.encerrada_em is not null or i.cena_id is distinct from rpg9.cena_atual())) then false
        when rpg9.cena_atual()$para$);
select pg_temp.integrar30('estado',$de$(v_mestre or f.dono_id = auth.uid())$de$,
    $para$(v_mestre or f.dono_id = auth.uid() or rpg9.delegada(p_sala,f.id,auth.uid()))
              and not exists(select from rpg9.invocacoes i where i.ficha_id=f.id
                and (i.encerrada_em is not null or i.cena_id is distinct from rpg9.cena_atual()))$para$);
select pg_temp.integrar30('estado',$de$'cartas', rpg9.cartas_da_ficha$de$,
    $para$'delegada',not v_mestre and f.tipo='npc',
                'cartas', rpg9.cartas_da_ficha$para$);
select pg_temp.integrar30('estado',$de$'tatica',c.tatica$de$,
    $para$'invocacao',(select jsonb_build_object('especie',r.especie,'unidade',r.unidade,'quantidade',r.quantidade,'controle',r.controle)
                    from rpg9.regras_invocacao r where r.carta_id=c.id and r.ativa),
                'tatica',c.tatica$para$);
select pg_temp.integrar30('estado',$de$and f.dono_id = auth.uid()
                and rpg9.pode_usar_basica$de$,
    $para$and (f.dono_id = auth.uid() or rpg9.delegada(p_sala,f.id,auth.uid()))
                and rpg9.pode_usar_basica$para$);
select pg_temp.integrar30('entregue',$de$select coalesce(($de$,
    $para$select exists(select from rpg9.invocacoes i where i.sala_id=p_sala and i.cena_id=rpg9.cena_atual()
        and i.encerrada_em is null and i.ficha_id is not null and rpg9.delegada(p_sala,i.ficha_id,auth.uid())
        and rpg9.ficha_tem_carta(p_sala,i.ficha_id,p_carta) and not rpg9.monte_oculto(p_sala,i.ficha_id,p_carta))
    or coalesce(($para$);
select pg_temp.integrar30('pode_consultar_carta',$de$f.dono_id=auth.uid()$de$,
    $para$(f.dono_id=auth.uid() or rpg9.delegada(p_sala,f.id,auth.uid()))$para$);
select pg_temp.integrar30('pode_ler_efeito',$de$f.dono_id=auth.uid()$de$,
    $para$(f.dono_id=auth.uid() or rpg9.delegada(p_sala.id,f.id,auth.uid()))$para$);
select pg_temp.integrar30('estrutura_conhecida',$de$f.dono_id=auth.uid()$de$,
    $para$(f.dono_id=auth.uid() or rpg9.delegada(s,f.id,auth.uid()))$para$);
select pg_temp.integrar30('estado_efeitos',$de$f.dono_id=auth.uid()$de$,
    $para$(f.dono_id=auth.uid() or rpg9.delegada(p_sala.id,f.id,auth.uid()))$para$);
select pg_temp.integrar30('recuperar_condicao',$de$f.dono_id=auth.uid()$de$,
    $para$(f.dono_id=auth.uid() or rpg9.delegada(sala.id,f.id,auth.uid()))$para$);
select pg_temp.integrar30('estado_cena',$de$coalesce(f.dono_id=auth.uid(),false)$de$,
    $para$(coalesce(f.dono_id=auth.uid(),false) or (v_rpg9 and rpg9.delegada(p_sala,f.id,auth.uid())))$para$);
select pg_temp.integrar30('alterar_cena',$de$(v_mestre or f.dono_id = auth.uid())$de$,
    $para$(v_mestre or f.dono_id = auth.uid() or (v_sala.modo='rpg9' and rpg9.delegada(p_sala,f.id,auth.uid())))$para$);
select pg_temp.integrar30('usar_cartas_interno',$de$(v_mestre or dono_id = autor_uso)$de$,
    $para$(v_mestre or dono_id = autor_uso or rpg9.delegada(p_sala.id,id,autor_uso))$para$);
select pg_temp.integrar30('usar_cartas_interno',$de$if dupla?'consequencia' then$de$,
    $para$if dupla is null and not p_defesa_dir and not v_carta.basica and exists(
            select from rpg9.regras_invocacao where carta_id=v_carta.id and ativa) then
            v_carta.uso:=jsonb_set(coalesce(v_carta.uso,'{}'),'{consequencia}',
                coalesce(v_carta.uso->'consequencia','{}')||'{"invocacao":true}'::jsonb);
        end if;
        if dupla?'consequencia' then$para$);
select pg_temp.integrar30('operar_tatica',$de$or dono_id=p.autor)$de$,
    $para$or dono_id=p.autor or rpg9.delegada(s.id,id,p.autor))$para$);
select pg_temp.integrar30('pendencias_direcionadas',$de$then p_sala.mestre_id=auth.uid() else$de$,
    $para$then p_sala.mestre_id=auth.uid() or rpg9.delegada(p_sala.id,f.id,auth.uid()) else$para$);
select pg_temp.integrar30('pendencias_direcionadas',$de$(f.dono_id=auth.uid() and rpg9.ficha_na_cena$de$,
    $para$((f.dono_id=auth.uid() or rpg9.delegada(p_sala.id,f.id,auth.uid())) and rpg9.ficha_na_cena$para$);
select pg_temp.integrar30('dados_ataques',$de$then p_sala.mestre_id=auth.uid() else$de$,
    $para$then p_sala.mestre_id=auth.uid() or rpg9.delegada(p_sala.id,f.id,auth.uid()) else$para$);
select pg_temp.integrar30('dados_ataques',$de$(f.dono_id=auth.uid() and rpg9.ficha_na_cena$de$,
    $para$((f.dono_id=auth.uid() or rpg9.delegada(p_sala.id,f.id,auth.uid())) and rpg9.ficha_na_cena$para$);
select pg_temp.integrar30('resolver_teste_direcionado',$de$and not mestre) or (ficha.tipo$de$,
    $para$and not mestre and not rpg9.delegada(p_sala.id,ficha.id,auth.uid())) or (ficha.tipo$para$);
select pg_temp.integrar30('responder_ataque',$de$and not mestre) or (ficha.tipo$de$,
    $para$and not mestre and not rpg9.delegada(p_sala.id,ficha.id,auth.uid())) or (ficha.tipo$para$);
select pg_temp.integrar30('aplicar_consequencia',$de$if cardinality(ids)=0 and a.alvejado_id$de$,
    $para$if a.consequencia='{"invocacao":true}' and a.alvejado_id is null and not a.dados ?| array['alvos_taticos','pessoa_recarga'] then
            ids:=array[a.ficha_id];
        end if;
        if cardinality(ids)=0 and a.alvejado_id$para$);
drop function pg_temp.integrar30(text,text,text);
