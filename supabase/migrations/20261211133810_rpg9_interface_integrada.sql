-- A tentativa pertence à pendência original. O chat conserva cada versão.
alter table rpg9.acoes_cartas add column avulsa jsonb;
alter table rpg9.testes_direcionados add column avulsa jsonb;

create function rpg9.resistencia_avulsa(s public.salas, acao text, d jsonb)
returns jsonb language plpgsql set search_path='' as $$
declare
    defesa boolean := d->>'origem'='defesa';
    ataque rpg9.acoes_cartas; teste rpg9.testes_direcionados; f rpg9.fichas; carta rpg9.cartas;
    mesa rpg9.mesas := rpg9.mesa_da_cena(s.id);
    id_origem uuid := (d->>'id')::uuid;
    mestre boolean := s.mestre_id=auth.uid();
    ficha_id uuid; titulo text; faces int; meta bigint; etiquetas jsonb;
    tentativa jsonb; evento jsonb; atributo text; valor int; dado int;
    bonus int:=0; bonus_carta int:=0; proposta int:=0; por_tipo bigint:=0; redutor int; efeito record;
    ajuste int; total bigint; passou boolean; desfecho text; saldo int;
begin
    if coalesce(d->>'origem','') not in ('defesa','resistencia')
        or (d->>'cena_id')::uuid is distinct from rpg9.cena_atual()
        or (d->>'sessao_id')::uuid is distinct from mesa.sessao_ativa_id
        or (not mestre and not rpg9.participa_cena(s.id,auth.uid()))
        or (rpg9.cena_atual() is not null and not exists(select from rpg9.cenas c where c.id=rpg9.cena_atual()
            and c.sala_id=s.id and c.estado='aberta' and c.sessao_id is not distinct from mesa.sessao_ativa_id))
        then raise exception 'Abra a cena atual da pendência.'; end if;
    if defesa then
        select * into ataque from rpg9.acoes_cartas a where a.id=id_origem and a.sala_id=s.id
            and a.cena_id is not distinct from rpg9.cena_atual() and a.sessao_id is not distinct from mesa.sessao_ativa_id
            and a.situacao='pendente' and a.alvejado_id is not null and a.defesa is null for update;
        if not found then raise exception 'Defesa encerrada ou de outra cena.'; end if;
        ficha_id:=ataque.alvejado_id; tentativa:=ataque.avulsa; faces:=rpg9.faces_da_acao(ataque);
        titulo:=ataque.personagem||' · '||ataque.nome; meta:=(ataque.dados->>'acerto')::bigint;
        etiquetas:=coalesce(ataque.consequencia->'etiquetas_dano','[]')||coalesce(ataque.consequencia->'etiquetas','[]');
    else
        select * into teste from rpg9.testes_direcionados t where t.id=id_origem and t.sala_id=s.id
            and t.chat_id is not distinct from rpg9.chat_atual(s.id) and t.resolvido_em is null
            and (t.regra?'acao_origem' or exists(select from rpg9.acoes_cartas a where a.id=t.lote and a.sala_id=s.id and a.consequencia?'resistencia')) for update;
        if not found then raise exception 'Resistência encerrada ou de outra cena.'; end if;
        ficha_id:=teste.ficha_id; tentativa:=teste.avulsa; faces:=teste.faces_dado; titulo:=teste.titulo; meta:=teste.nd;
        etiquetas:=coalesce(teste.regra#>'{consequencia_do_uso,resistencia,etiquetas}',teste.regra->'etiquetas_resistencia');
        bonus:=coalesce((teste.regra->>'bonus')::int,0);
    end if;
    select * into strict f from rpg9.fichas where sala_id=s.id and id=ficha_id;
    if not rpg9.ficha_na_cena(s.id,f.id) then raise exception 'O alvo saiu da cena.'; end if;
    if tentativa->>'versao' is distinct from d->>'versao' then raise exception 'A tentativa mudou. Consulte a mensagem atual.'; end if;
    if acao='rolar_avulsa' then
        if (f.tipo='npc' and not mestre) or (f.tipo<>'npc' and f.dono_id is distinct from auth.uid())
            then raise exception 'Somente quem controla o alvo pode rolar.'; end if;
        if tentativa->>'estado'='revisao' then raise exception 'Aguarde a validação do mestre.'; end if;
        if not mestre and s.dado_modo='bloqueado' then raise exception 'Dados bloqueados pelo mestre.'; end if;
        perform rpg9.conferir_condicao(s.id,f.id,case when defesa then 'defender' else 'teste' end);
        atributo:=coalesce(tentativa->>'atributo',d->>'atributo');
        valor:=coalesce((f.atuais->>atributo)::int,(f.atributos->>atributo)::int);
        if valor is null or atributo not in ('F','A','V','I','P','D','E','C','S') then raise exception 'Escolha um atributo preenchido.'; end if;
        redutor:=rpg9.redutor(s.id,f.id);
        select * into efeito from rpg9.ajuste_por_efeitos(s.id,f.id,atributo);
        select a.resistencia into por_tipo from rpg9.afinidades_por_tipo(s.id,f.id,etiquetas) a;
        -- Só a primeira tentativa usa o exemplar e gasta seus recursos.
        if tentativa is null then
            proposta:=coalesce((d->>'proposta')::int,0);
            if proposta not between -9999 and 9999 then raise exception 'Ajuste proposto fora do limite.'; end if;
            if d->>'carta_id' is not null then
                select * into strict carta from rpg9.cartas c where c.sala_id=s.id and c.id=(d->>'carta_id')::uuid;
                if not carta.basica and not exists(select from rpg9.vinculos v where v.sala_id=s.id and v.ficha_id=f.id
                    and v.carta_id=carta.id and not v.descartada and not v.no_monte and v.quantidade>0 and v.pronta_turno<=f.passo)
                    then raise exception 'Escolha uma carta disponível na Mão.'; end if;
                perform rpg9.usar_cartas_interno(s,jsonb_build_object('ficha_id',f.id,'revisao',f.revisao,
                    'turno',mesa.turno,'sessao_id',mesa.sessao_ativa_id,'reagir',true,'resistencia_avulsa',true,'atacante_aparo',ataque.ficha_id,
                    'acoes',jsonb_build_array(jsonb_build_object('id',carta.id,'revisao',carta.revisao,'rolar',false,'pessoa_recarga',f.id))),true,faces);
            end if;
            tentativa:=jsonb_build_object('carta_id',carta.id,'carta',carta.nome,'proposta',proposta,
                'atributo_aparo',carta.uso#>>'{aparar,atributo}','bonus_aparo',case when carta.uso->>'desgaste'='defesa' then
                    greatest(0,coalesce((carta.uso#>>'{aparar,bonus}')::int,0)-coalesce((select desgaste from rpg9.vinculos v where v.ficha_id=f.id and v.carta_id=carta.id),0))
                    else coalesce((carta.uso#>>'{aparar,bonus}')::int,0) end);
        end if;
        bonus_carta:=case when tentativa->>'atributo_aparo'=atributo then (tentativa->>'bonus_aparo')::int else 0 end;
        dado:=rpg9.rolar_dx(faces);
        total:=dado::bigint+valor+bonus+por_tipo+redutor+efeito.delta+bonus_carta+(tentativa->>'proposta')::int;
        tentativa:=tentativa||jsonb_build_object('estado','revisao','versao',gen_random_uuid(),'atributo',atributo,'valor',valor,
            'dado',dado,'faces_dado',faces,'bonus',bonus,'tipo',por_tipo,'efeitos',efeito.delta,'redutor',redutor,'bonus_carta',bonus_carta,'total',total);
        select greatest(0,ff.pa+rpg9.ajuste_pa_condicoes(s.id,f.id)-rpg9.pa_de_protecao(s.id,f.id)) into saldo from rpg9.fichas ff where ff.id=f.id;
        evento:=rpg9.publicar_dado(s.id,format(E'%s → %s · Resistência Avulsa %s contra %s · Aguarda validação%s\n1d%s → %s · %s %s · Carta: %s (%s) · Bônus %s · Tipos %s · Efeitos %s · Forças %s · Proposta %s',
            titulo,f.nome,total,meta,case when mesa.turnos_ativos then ' · Saldo '||saldo||' PA' else '' end,
            faces,dado,atributo,valor,coalesce(tentativa->>'carta','nenhuma'),bonus_carta,bonus,por_tipo,efeito.delta,redutor,tentativa->>'proposta'));
        tentativa:=tentativa||jsonb_build_object('evento',evento->'id');
    else
        if not mestre then raise exception 'Somente o mestre pode validar ou refazer.'; end if;
        if tentativa->>'estado' is distinct from 'revisao' then raise exception 'Esta tentativa não aguarda validação.'; end if;
        if acao='refazer_avulsa' then
            atributo:=d->>'atributo';
            if atributo is null or coalesce(f.atuais->>atributo,f.atributos->>atributo) is null or atributo not in ('F','A','V','I','P','D','E','C','S') then raise exception 'Escolha o atributo correto.'; end if;
            evento:=rpg9.publicar_dado(s.id,format('%s → %s · Tentativa com %s (total %s) substituída · Rolar novamente com %s.',
                titulo,f.nome,tentativa->>'atributo',tentativa->>'total',atributo));
            tentativa:=tentativa||jsonb_build_object('estado','refazer','atributo',atributo,'versao',gen_random_uuid(),'evento',evento->'id');
        else
            ajuste:=coalesce((d->>'ajuste')::int,0);
            if ajuste not between -9999 and 9999 then raise exception 'Ajuste fora do limite.'; end if;
            total:=(tentativa->>'total')::bigint+ajuste; passou:=total>=meta;
            tentativa:=tentativa||jsonb_build_object('estado','validada','ajuste',ajuste,'corrigido',total);
            if defesa then
                update rpg9.acoes_cartas set defesa=tentativa||jsonb_build_object('modo','avulsa','total',total,'acertou',not passou,'por',auth.uid()),
                    situacao=case when passou then 'dispensada' else 'pendente' end,resolvida_em=case when passou then now() end,
                    resolvida_por=case when passou then auth.uid() end where id=id_origem;
                if passou then perform rpg9.disparar_gatilhos(s.id,'defender',ataque.id::text,f.id,(tentativa->>'carta_id')::uuid,ataque.ficha_id); end if;
                desfecho:=case when passou then 'Defendeu · Sem consequência do ataque' else 'Atingiu · Consequência pendente do mestre' end;
            else
                if teste.regra?'consequencia_do_uso' then desfecho:=rpg9.desfecho_do_uso(s.id,teste,passou);
                elsif passou then desfecho:=teste.regra->>'sucesso';
                else desfecho:=rpg9.aplicar_falha_direcionada(s.id,f,teste); end if;
                update rpg9.testes_direcionados set resolvido_em=now(),resolvido_por=auth.uid(),
                    resultado=tentativa||jsonb_build_object('atributo',tentativa->'valor','sigla',tentativa->'atributo','total',total,'sucesso',passou,'consequencia',desfecho) where id=id_origem;
                desfecho:=concat_ws(' · ',case when passou then 'Resistiu' else 'Falhou' end,nullif(trim(desfecho),''));
            end if;
            perform rpg9.disparar_gatilhos(s.id,'natural',id_origem::text||'/avulsa',f.id,(tentativa->>'carta_id')::uuid,ataque.ficha_id,
                (tentativa->>'dado')::int,faces);
            evento:=rpg9.publicar_dado(s.id,format('%s → %s · Total original %s · Ajuste %s · Total corrigido %s contra %s · %s',
                titulo,f.nome,tentativa->>'total',ajuste,total,meta,desfecho));
        end if;
    end if;
    if defesa then update rpg9.acoes_cartas set avulsa=tentativa where id=id_origem;
    else update rpg9.testes_direcionados set avulsa=tentativa where id=id_origem; end if;
    return evento;
end $$;
revoke all on function rpg9.resistencia_avulsa(public.salas,text,jsonb) from public,anon,authenticated;

-- Pontos de integração versionados. Abortar se o corpo instalado divergir.
create function pg_temp.integrar12(proc regprocedure, antes text, depois text) returns void language plpgsql as $$
declare def text:=pg_get_functiondef(proc);
begin
    if length(def)-length(replace(def,antes,''))<>length(antes) then raise exception 'Integração inesperada em %: %',proc,antes; end if;
    execute replace(def,antes,depois);
end $$;

select pg_temp.integrar12('rpg9.operar(uuid,text,jsonb)','    case p_acao',$p$    case p_acao
        when 'rolar_avulsa','validar_avulsa','refazer_avulsa' then v_evento:=rpg9.resistencia_avulsa(v_sala,p_acao,p_dados);$p$);
select pg_temp.integrar12('rpg9.dados_ataques(public.salas)', $p$'alvo_id',f.id$p$, $p$'avulsa',a.avulsa,'alvo_id',f.id$p$);
select pg_temp.integrar12('rpg9.pendencias_direcionadas(public.salas)', $p$'ficha_id',f.id$p$,
    $p$'avulsa',t.avulsa,'resistencia',(t.regra?'acao_origem' or exists(select from rpg9.acoes_cartas a where a.id=t.lote and a.sala_id=t.sala_id and a.consequencia?'resistencia')),'ficha_id',f.id$p$);
select pg_temp.integrar12('rpg9.responder_ataque(public.salas,jsonb)','    faces := rpg9.faces_da_acao(ataque);',
    $p$    if ataque.avulsa is not null then raise exception 'A Resistência Avulsa aguarda o mestre.'; end if;
    faces := rpg9.faces_da_acao(ataque);$p$);
select pg_temp.integrar12('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)','    perform rpg9.conferir_condicao',
    $p$    if teste.avulsa is not null then raise exception 'A Resistência Avulsa aguarda o mestre.'; end if;
    perform rpg9.conferir_condicao$p$);

-- O sinal privativo só vale em uma defesa iniciada pelo servidor. O uso normal
-- de uma carta não pode ativá-lo enviando uma chave adicional ao RPC.
select pg_temp.integrar12('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)','    v_aparar boolean;',
    $p$    avulsa boolean:=p_defesa_dir and coalesce(p_dados->'resistencia_avulsa'='true'::jsonb,false);
    v_aparar boolean;$p$);
select pg_temp.integrar12('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)',
    'if v_reacao and not v_aparar and not coalesce','if v_reacao and not avulsa and not v_aparar and not coalesce');
select pg_temp.integrar12('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)',
    'v_consequencia:=case when v_aparar then','v_consequencia:=case when v_aparar or avulsa then');
select pg_temp.integrar12('rpg9.estado(uuid)', $p$'uso',c.uso,'categoria_id'$p$,
    $p$'uso',c.uso,'texto',c.texto,'alvo',c.alvo,'duracao',c.duracao,
                'efeito_equipado',(select e.ajustes->'modificador' from rpg9.efeitos e where e.carta_id=c.id and not e.fim_manual limit 1),
                'recargas',(select jsonb_object_agg(r.ficha_id,r.libera_minuto-v_mesa.minuto_narrativo)
                    from rpg9.recargas_narrativas r join rpg9.fichas alvo on alvo.id=r.ficha_id
                    where r.sala_id=p_sala and r.carta_id=c.id and rpg9.ficha_na_cena(p_sala,alvo.id)
                    and (v_mestre or alvo.dono_id=auth.uid() or (r.tipo='pessoa_dia' and rpg9.alvo_de_ataque(v_sala,alvo.id)))),
                'categoria_id'$p$);
select pg_temp.integrar12('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)',
    '    v_resumo text;', '    resumos text[]; v_resumo text;');
select pg_temp.integrar12('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)',
    '        v_linhas := array_append(v_linhas, v_linha);',
    $p$        resumos:=array_append(resumos, concat_ws(' · ',v_carta.nome,
            case when alvo is not null then 'Alvo '||nome_alvo end,
            case when v_dados?'acerto' then 'Acerto '||(v_dados->>'acerto') end,
            case when alvo is not null then 'Aguardando defesa' when v_consequencia<>'{}' then 'Consequência pendente' else 'Uso registrado' end));
        v_linhas := array_append(v_linhas, v_linha);$p$);
select pg_temp.integrar12('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)',
    $p$format(E'%s\n%s',v_ficha.nome,array_to_string(v_linhas,E'\n'))$p$,
    $p$format(E'%s · %s\nDetalhes da jogada\n%s',v_ficha.nome,array_to_string(resumos,' / '),array_to_string(v_linhas,E'\n'))$p$);
select pg_temp.integrar12('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)',
    $p$E'%s · Turno %s\n%s\nNesta ação: %s PA · Restam %s/%s PA%s',
        v_ficha.nome, v_mesa.turno, array_to_string(v_linhas, E'\n'),$p$,
    $p$E'%s · Turno %s · %s\nNesta ação: %s PA · Restam %s/%s PA%s',
        v_ficha.nome, v_mesa.turno, array_to_string(resumos,' / '),$p$);
select pg_temp.integrar12('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)',
    $p$v_reservado) else '' end));$p$,
    $p$v_reservado) else '' end)||E'\nDetalhes da jogada\n'||array_to_string(v_linhas,E'\n'));$p$);

select pg_temp.integrar12('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)',
    '        if not v_reacao and v_carta.tipo', $p$        if avulsa and not v_aparar and v_carta.tipo='Proteção' and v_carta.pa>0 then
            -- A reserva da proteção equipada já foi descontada do saldo disponível.
            v_carta.pa:=0;
            v_carta.limite_uso:='livre';
        end if;
        if not v_reacao and v_carta.tipo$p$);
