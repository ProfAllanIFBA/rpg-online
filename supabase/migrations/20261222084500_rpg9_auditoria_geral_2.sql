-- Correções da Auditoria Geral 2. Reutilizar o plano de execução na conexão,
-- sempre reavaliando as permissões e o contexto na chamada atual.
CREATE OR REPLACE FUNCTION rpg9.cena_atual()
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
    return nullif(current_setting('rpg9.cena',true),'')::uuid;
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.delegada(s uuid, f uuid, u uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
    return exists(select from rpg9.invocacoes i join rpg9.elenco e using(sala_id,cena_id,ficha_id)
        where i.ficha_id=f and i.sala_id=s and i.cena_id=rpg9.cena_atual() and i.encerrada_em is null
        and i.controlador=u and e.participa and e.visivel and rpg9.participa_cena(s,u)
        and exists(select from public.participantes where sala_id=s and usuario_id=u));
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.efeito_visivel_na_cena(p_efeito rpg9.efeitos)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
    return p_efeito.publico and p_efeito.carta_id is null
        and p_efeito.cena_id is not distinct from rpg9.cena_atual()
        and rpg9.efeito_ativo(p_efeito,(rpg9.mesa_da_cena(p_efeito.sala_id)).turno) and (
        (p_efeito.cena_id is not distinct from rpg9.cena_atual() and not exists(select from rpg9.efeitos_alvos a where a.efeito_id=p_efeito.id))
        or exists(select from rpg9.efeitos_alvos a join rpg9.pinos_contexto(p_efeito.sala_id) p
            on p.sala_id=a.sala_id and p.ficha_id=a.ficha_id and p.visivel join rpg9.fichas f on f.id=a.ficha_id where a.efeito_id=p_efeito.id
            and not a.encerrado and (a.expira_passo is null or f.passo<a.expira_passo))
    );
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.efeitos_ativos_da_ficha(p_sala uuid, p_ficha uuid)
 RETURNS SETOF rpg9.efeitos
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
    return query
    select e.* from rpg9.efeitos_alvos a
    join rpg9.efeitos e on e.sala_id=a.sala_id and e.id=a.efeito_id
    join rpg9.fichas f on f.id=a.ficha_id
    where a.sala_id=p_sala and a.ficha_id=p_ficha and not a.encerrado and e.ativado and not e.fim_manual and not e.instantaneo
        and coalesce(e.expira_minuto>rpg9.minuto_da_mesa(p_sala),true) and (a.expira_passo is null or f.passo<a.expira_passo)
    union all
    select e.* from rpg9.vinculos v
    join rpg9.efeitos e on e.sala_id=v.sala_id and e.carta_id=v.carta_id and not e.fim_manual
    join rpg9.fichas f on f.id=v.ficha_id join rpg9.cartas c on c.id=v.carta_id
    where v.sala_id=p_sala and v.ficha_id=p_ficha and not v.no_monte and (not c.uso?'local_equipamento' or v.quantidade>0) and v.pronta_turno<=f.passo and (not coalesce((c.uso->>'empunhar')::boolean,false) or v.empunhada)
    union all
    select e.* from rpg9.fichas f join rpg9.efeitos e on e.sala_id=f.sala_id
        and e.carta_id in (f.raca_id,f.arquetipo_id) and not e.fim_manual
    where f.sala_id=p_sala and f.id=p_ficha;
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.ficha_na_cena(p_sala uuid, p_ficha uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
    return case when exists(select from rpg9.invocacoes i where i.ficha_id=p_ficha
        and (i.encerrada_em is not null or i.cena_id is distinct from rpg9.cena_atual())) then false
        when rpg9.cena_atual() is not null then exists(
        select from rpg9.elenco where cena_id=rpg9.cena_atual() and sala_id=p_sala and ficha_id=p_ficha and participa)
    else not exists(select from rpg9.elenco e join rpg9.cenas c on c.id=e.cena_id
        where e.sala_id=p_sala and e.ficha_id=p_ficha and e.participa and c.estado='aberta'
            and c.sessao_id is not distinct from rpg9.sessao_ativa(p_sala)) end;
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.ficha_tem_carta(p_sala uuid, p_ficha uuid, p_carta uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
    return not exists(select from rpg9.bloqueios_cartas
        where sala_id=p_sala and ficha_id=p_ficha and carta_id=p_carta)
    and (
        exists(select from rpg9.destinos_carta where sala_id=p_sala and ficha_id=p_ficha and carta_id=p_carta)
        or exists(select from rpg9.vinculos where sala_id=p_sala and ficha_id=p_ficha and carta_id=p_carta)
        or exists(select from rpg9.fichas f join rpg9.cartas c on c.sala_id=f.sala_id
            where f.sala_id=p_sala and f.id=p_ficha and c.id=p_carta and c.inicial
                and f.tipo='jogador' and not f.formacao_confirmada)
    );
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.participa_cena(p_sala uuid, p_usuario uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
    return case when rpg9.cena_atual() is not null then exists(select from rpg9.cenas c join rpg9.elenco e on e.cena_id=c.id
        join rpg9.fichas f on f.id=e.ficha_id where c.id=rpg9.cena_atual() and c.sala_id=p_sala and c.estado='aberta'
        and c.sessao_id is not distinct from rpg9.sessao_ativa(p_sala) and e.participa and f.dono_id=p_usuario)
    else not exists(select from rpg9.cenas c where c.sala_id=p_sala and c.sessao_id is not distinct from rpg9.sessao_ativa(p_sala) and c.estado='aberta') end;
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.sessao_ativa(p_sala uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
    return (select sessao_ativa_id from rpg9.mesas where sala_id = p_sala);
end;
$function$;

-- Alterações pontuais nas funções extensas. Recusar uma base divergente.
do $ag2$
declare
    trecho record;
    fonte text;
begin
    for trecho in select * from (values
        ('rpg9.estado(uuid)',
         $a$'cena_acoes', v_mesa.cena_acoes,$a$,
         $b$'cena_revisao', v_mesa.cena_revisao, 'cena_acoes', v_mesa.cena_acoes,$b$),

        -- O cliente antigo pode omitir o campo. Ele nunca define o dado.
        ('rpg9.rolar_avulso(public.salas,jsonb)',
         $a$        faces := rpg9.dado_faces(p_sala.id);$a$,
         $b$        faces := rpg9.dado_faces(p_sala.id);
        if p_dados ? 'faces_esperadas' and p_dados->'faces_esperadas' is distinct from to_jsonb(faces) then
            raise exception using errcode='P9001',
                message='O dado da mesa mudou para d'||faces||'. Confira e confirme novamente. Nenhum dado foi rolado.';
        end if;$b$),

        -- Sinalizar apenas o relato completo que contém a rolagem.
        -- Os resumos de terceiros ficam intactos, assim como as respostas sem dado.
        ('rpg9.responder_ataque(public.salas,jsonb)',
         $a$rpg9.publicar_dado(p_sala.id,format('%s contra %s$a$,
         $b$rpg9.publicar_dado(p_sala.id,
        case when resposta in ('rolar','aparar') then '🎲 ' else '' end || format('%s contra %s$b$),
        ('rpg9.resistencia_avulsa(public.salas,text,jsonb)',
         $a$format(E'%s → %s · Resistência Avulsa %s contra$a$,
         $b$format(E'🎲 %s → %s · Resistência Avulsa %s contra$b$),
        ('rpg9.responder_ataque(public.salas,jsonb)',
         $a$else 'Defendeu' end);$a$,
         $b$else 'Defendeu' end)
        || jsonb_build_object('rolagem',resposta in ('rolar','aparar'));$b$),
        ('rpg9.resistencia_avulsa(public.salas,text,jsonb)',
         $a$case when acao='rolar_avulsa' then f.dono_id end);$a$,
         $b$case when acao='rolar_avulsa' then f.dono_id end)
        || jsonb_build_object('rolagem',acao='rolar_avulsa');$b$)
    ) as mudancas(assinatura,antes,depois) loop
        fonte:=pg_get_functiondef(trecho.assinatura::regprocedure);
        if length(fonte)-length(replace(fonte,trecho.antes,''))<>length(trecho.antes) then
            raise exception 'Confira a versão de % antes da correção AG2.', trecho.assinatura;
        end if;
        execute replace(fonte,trecho.antes,trecho.depois);
    end loop;
end $ag2$;
