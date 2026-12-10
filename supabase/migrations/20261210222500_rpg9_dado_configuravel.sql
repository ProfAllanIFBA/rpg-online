-- Revisão 00-E. O dado fica na mesa, compartilhado por suas cenas e sessões.
alter table rpg9.mesas add column faces_dado integer not null default rpg9.dado_faces()
    check (faces_dado between 3 and 9999);
alter table rpg9.testes drop constraint testes_faces_dado_check,
    add constraint testes_faces_dado_check check (faces_dado between 3 and 9999);
alter table rpg9.testes_direcionados drop constraint testes_direcionados_faces_dado_check,
    add constraint testes_direcionados_faces_dado_check check (faces_dado between 3 and 9999);
alter table rpg9.jogadas drop constraint jogadas_dado_check,
    add constraint jogadas_dado_check check (dado between 1 and 9999);

create function rpg9.dado_faces(p_sala uuid) returns integer
language sql stable set search_path = '' as $$
    select faces_dado from rpg9.mesas where sala_id=p_sala
$$;

-- Limites acumulados arredondados ao mais próximo, com empates para cima.
create or replace function rpg9.faixa_dx(p_valor integer,p_faces integer) returns integer
language sql immutable set search_path = '' as $$
    select case when p_valor <= (3*p_faces+5)/10 then 1
                when p_valor <= (7*p_faces+5)/10 then 2
                else 3 end
$$;

-- Ações legadas sem rolagem não gravavam faces. Antes da 00-A a escala era d10.
create function rpg9.faces_da_acao(acao rpg9.acoes_cartas) returns integer
language sql immutable set search_path = '' as $$
    select coalesce((acao.dados->>'faces_dado')::integer,
        case when acao.criada_em < timestamptz '2026-12-02 10:10:07+00' then 10 else rpg9.dado_faces() end)
$$;

CREATE OR REPLACE FUNCTION rpg9.dados_da_carta(p_carta rpg9.cartas, p_ficha rpg9.fichas, p_ajuste integer, faces integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    dado_acerto integer;
    dado_efeito integer;
    base integer;
    rotulo text;
    indice integer;
    resultado text := ''; acerto jsonb; efeito jsonb; redutor integer:=rpg9.redutor(p_ficha.sala_id,p_ficha.id); faixa integer;
begin
    if p_ajuste not between -9999 and 9999 or (not p_carta.rolar_acerto and p_carta.faixas is null) then
        raise exception 'Rolagem ou ajuste inválido para esta carta.';
    end if;
    if p_carta.rolar_acerto then
        dado_acerto := rpg9.rolar_dx(faces);
        acerto:=rpg9.parcela_carta(p_ficha,dado_acerto,p_carta.atributo_acerto,
            p_carta.bonus_acerto,p_carta.nivel_acerto,case when p_carta.faixas is null then p_ajuste else 0 end,redutor,false);
        resultado:=' · Acerto · 1d (d'||faces||'): '||(acerto->>'texto');
    end if;
    if p_carta.faixas is not null then
        dado_efeito := rpg9.rolar_dx(faces);
        faixa:=greatest(1,dado_efeito+redutor*faces/10);
        indice:=rpg9.faixa_dx(faixa,faces);
        base:=p_carta.faixas[indice];
        efeito:=rpg9.parcela_carta(p_ficha,base,p_carta.atributo,p_carta.bonus_efeito,p_carta.nivel_efeito,p_ajuste,0,true);
        rotulo := case
            when p_carta.resultado_efeito='dano' then 'Dano'
            when p_carta.resultado_efeito='efeito' then 'Efeito'
            when p_carta.tipo='Arma' then 'Dano'
            else 'Potência' end;
        resultado := resultado || format(' · %s%s · 1d* (d%s): natural %s%s → faixa %s = %s · %s',
            rotulo, case when p_carta.rolar_acerto then ' (se acertar)' else '' end, faces, dado_efeito,
            case when redutor<0 then rpg9.nota_forcas(redutor)||format(' (ajuste de faixa %s → %s)',redutor*faces/10,faixa) else '' end,
            (array['I','II','III'])[indice], base, efeito->>'texto');
    end if;
    return jsonb_strip_nulls(jsonb_build_object('texto',resultado,'faces_dado',faces,'d10_acerto',dado_acerto,'acerto',acerto->'total','d10_efeito',dado_efeito,'faixa',faixa,'faixa_indice',indice,'valor_faixa',base,'potencia',efeito->'total','redutor',redutor));
end;
$function$;

do $migration$
declare source text := pg_get_functiondef('rpg9.liberar_teste_direcionado(uuid,jsonb)'::regprocedure); patch record;
begin
    for patch in select * from (values
        ($old$p_dados jsonb)$old$, $new$p_dados jsonb, p_faces integer)$new$, 1),
        ($old$ficha_id,titulo,nd,regra)$old$, $new$ficha_id,titulo,nd,regra,faces_dado)$new$, 1),
        ($old$tarefa.nd,tarefa.teste_direcionado from$old$, $new$tarefa.nd,tarefa.teste_direcionado,p_faces from$new$, 1),
        ($old$Teste liberado · %s · %s contra ND %s · %s',
        tarefa.titulo,tarefa.teste_direcionado->>'atributo',tarefa.nd,participantes$old$, $new$Teste liberado · %s · 1d (d%s) + %s contra ND %s · %s',
        tarefa.titulo,p_faces,tarefa.teste_direcionado->>'atributo',tarefa.nd,participantes$new$, 1)
    ) as edits(old_text,new_text,occurrences) loop
        if length(source)-length(replace(source,patch.old_text,''))<>patch.occurrences*length(patch.old_text) then
            raise exception 'Confira a definição instalada de rpg9.liberar_teste_direcionado(uuid,jsonb).';
        end if;
        source:=replace(source,patch.old_text,patch.new_text);
    end loop;
    execute source;
end $migration$;

do $migration$
declare source text := pg_get_functiondef('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)'::regprocedure); patch record;
begin
    for patch in select * from (values
        ($old$p_defesa_dir boolean)$old$, $new$p_defesa_dir boolean, p_faces integer)$new$, 1),
        ($old$    v_mesa rpg9.mesas;$old$, $new$    v_mesa rpg9.mesas;
    faces integer;$new$, 1),
        ($old$    v_mesa:=rpg9.mesa_da_cena(p_sala.id);$old$, $new$    v_mesa:=rpg9.mesa_da_cena(p_sala.id);
    faces:=coalesce(p_faces,v_mesa.faces_dado);$new$, 1),
        ($old$v_dados:='{}'; v_consequencia:=$old$, $new$v_dados:=jsonb_build_object('faces_dado',faces); v_consequencia:=$new$, 1),
        ($old$coalesce((v_acao->>'bonus')::integer,0));$old$, $new$coalesce((v_acao->>'bonus')::integer,0),faces);$new$, 1)
    ) as edits(old_text,new_text,occurrences) loop
        if length(source)-length(replace(source,patch.old_text,''))<>patch.occurrences*length(patch.old_text) then
            raise exception 'Confira a definição instalada de rpg9.usar_cartas_interno(public.salas,jsonb,boolean).';
        end if;
        source:=replace(source,patch.old_text,patch.new_text);
    end loop;
    execute source;
end $migration$;

do $migration$
declare source text := pg_get_functiondef('rpg9.responder_ataque(public.salas,jsonb)'::regprocedure); patch record;
begin
    for patch in select * from (values
        ($old$faces := coalesce((ataque.dados->>'faces_dado')::integer,10);$old$, $new$faces := rpg9.faces_da_acao(ataque);$new$, 1),
        ($old$    if resposta='aparar' and faces<>rpg9.dado_faces() then
        raise exception 'O dado do ataque mudou; use a defesa direta para manter a escala original.';
    end if;
$old$, $new$$new$, 1),
        ($old$        ),true);$old$, $new$        ),true,faces);$new$, 1)
    ) as edits(old_text,new_text,occurrences) loop
        if length(source)-length(replace(source,patch.old_text,''))<>patch.occurrences*length(patch.old_text) then
            raise exception 'Confira a definição instalada de rpg9.responder_ataque(public.salas,jsonb).';
        end if;
        source:=replace(source,patch.old_text,patch.new_text);
    end loop;
    execute source;
end $migration$;

do $migration$
declare source text := pg_get_functiondef('rpg9.dados_ataques(public.salas)'::regprocedure); patch record;
begin
    for patch in select * from (values
        ($old$coalesce((a.dados->>'faces_dado')::integer,10)$old$, $new$rpg9.faces_da_acao(a)$new$, 1)
    ) as edits(old_text,new_text,occurrences) loop
        if length(source)-length(replace(source,patch.old_text,''))<>patch.occurrences*length(patch.old_text) then
            raise exception 'Confira a definição instalada de rpg9.dados_ataques(public.salas).';
        end if;
        source:=replace(source,patch.old_text,patch.new_text);
    end loop;
    execute source;
end $migration$;

do $migration$
declare source text := pg_get_functiondef('rpg9.estado(uuid)'::regprocedure); patch record;
begin
    for patch in select * from (values
        ($old$'faces_dado',rpg9.dado_faces()$old$, $new$'faces_dado',v_mesa.faces_dado$new$, 1)
    ) as edits(old_text,new_text,occurrences) loop
        if length(source)-length(replace(source,patch.old_text,''))<>patch.occurrences*length(patch.old_text) then
            raise exception 'Confira a definição instalada de rpg9.estado(uuid).';
        end if;
        source:=replace(source,patch.old_text,patch.new_text);
    end loop;
    execute source;
end $migration$;

do $migration$
declare source text := pg_get_functiondef('rpg9.criar_teste(uuid,jsonb)'::regprocedure); patch record;
begin
    for patch in select * from (values
        ($old$defensor_id, atributo_npc, bonus_npc)$old$, $new$defensor_id, atributo_npc, bonus_npc, faces_dado)$new$, 1),
        ($old$v_defensor, p_dados->>'atributo_npc', v_bonus_npc)$old$, $new$v_defensor, p_dados->>'atributo_npc', v_bonus_npc, rpg9.dado_faces(p_sala))$new$, 1)
    ) as edits(old_text,new_text,occurrences) loop
        if length(source)-length(replace(source,patch.old_text,''))<>patch.occurrences*length(patch.old_text) then
            raise exception 'Confira a definição instalada de rpg9.criar_teste(uuid,jsonb).';
        end if;
        source:=replace(source,patch.old_text,patch.new_text);
    end loop;
    execute source;
end $migration$;

do $migration$
declare source text := pg_get_functiondef('rpg9.aplicar_consequencia(uuid,jsonb)'::regprocedure); patch record;
begin
    for patch in select * from (values
        ($old$                )));$old$, $new$                )),rpg9.faces_da_acao(a));$new$, 1)
    ) as edits(old_text,new_text,occurrences) loop
        if length(source)-length(replace(source,patch.old_text,''))<>patch.occurrences*length(patch.old_text) then
            raise exception 'Confira a definição instalada de rpg9.aplicar_consequencia(uuid,jsonb).';
        end if;
        source:=replace(source,patch.old_text,patch.new_text);
    end loop;
    execute source;
end $migration$;

do $migration$
declare source text := pg_get_functiondef('rpg9.consequencias_do_uso(rpg9.acoes_cartas,uuid[],jsonb)'::regprocedure); patch record;
begin
    for patch in select * from (values
        ($old$||'.')));$old$, $new$||'.')),rpg9.faces_da_acao(acao));$new$, 1)
    ) as edits(old_text,new_text,occurrences) loop
        if length(source)-length(replace(source,patch.old_text,''))<>patch.occurrences*length(patch.old_text) then
            raise exception 'Confira a definição instalada de rpg9.consequencias_do_uso(rpg9.acoes_cartas,uuid[],jsonb).';
        end if;
        source:=replace(source,patch.old_text,patch.new_text);
    end loop;
    execute source;
end $migration$;

do $migration$
declare source text := pg_get_functiondef('rpg9.rolar_avulso(public.salas,jsonb)'::regprocedure); patch record;
begin
    for patch in select * from (values
        ($old$    v_dado integer; redutor integer;$old$, $new$    v_dado integer; redutor integer;
    faces integer;$new$, 1),
        ($old$        v_dado := rpg9.rolar_dx(rpg9.dado_faces());$old$, $new$        faces := rpg9.dado_faces(p_sala.id);
        v_dado := rpg9.rolar_dx(faces);$new$, 1),
        ($old$rpg9.dado_faces()$old$, $new$faces$new$, 3)
    ) as edits(old_text,new_text,occurrences) loop
        if length(source)-length(replace(source,patch.old_text,''))<>patch.occurrences*length(patch.old_text) then
            raise exception 'Confira a definição instalada de rpg9.rolar_avulso(public.salas,jsonb).';
        end if;
        source:=replace(source,patch.old_text,patch.new_text);
    end loop;
    execute source;
end $migration$;

do $migration$
declare source text := pg_get_functiondef('rpg9.recuperar_condicao(public.salas,text,jsonb)'::regprocedure); patch record;
begin
    for patch in select * from (values
        ($old$faces:=rpg9.dado_faces();$old$, $new$faces:=rpg9.dado_faces(sala.id);$new$, 1)
    ) as edits(old_text,new_text,occurrences) loop
        if length(source)-length(replace(source,patch.old_text,''))<>patch.occurrences*length(patch.old_text) then
            raise exception 'Confira a definição instalada de rpg9.recuperar_condicao(public.salas,text,jsonb).';
        end if;
        source:=replace(source,patch.old_text,patch.new_text);
    end loop;
    execute source;
end $migration$;

do $migration$
declare source text := pg_get_functiondef('rpg9.iniciar_trabalho(public.salas,jsonb)'::regprocedure); patch record;
begin
    for patch in select * from (values
        ($old$faces:=rpg9.dado_faces();$old$, $new$faces:=rpg9.dado_faces(sala.id);$new$, 1),
        ($old$    if prazo=agora then$old$, $new$    if dado is not null then
        perform rpg9.disparar_gatilhos(sala.id,'natural','oficina/'||trabalho,ficha.id,null,null,dado,faces);
    end if;
    if prazo=agora then$new$, 1)
    ) as edits(old_text,new_text,occurrences) loop
        if length(source)-length(replace(source,patch.old_text,''))<>patch.occurrences*length(patch.old_text) then
            raise exception 'Confira a definição instalada de rpg9.iniciar_trabalho(public.salas,jsonb).';
        end if;
        source:=replace(source,patch.old_text,patch.new_text);
    end loop;
    execute source;
end $migration$;

do $migration$
declare source text := pg_get_functiondef('rpg9.fechar_etapa(uuid,jsonb)'::regprocedure); patch record;
begin
    for patch in select * from (values
        ($old$'lado', lado, 'total', dado$old$, $new$'lado', lado, 'dado', dado, 'total', dado$new$, 1)
    ) as edits(old_text,new_text,occurrences) loop
        if length(source)-length(replace(source,patch.old_text,''))<>patch.occurrences*length(patch.old_text) then
            raise exception 'Confira a definição instalada de rpg9.fechar_etapa(uuid,jsonb).';
        end if;
        source:=replace(source,patch.old_text,patch.new_text);
    end loop;
    execute source;
end $migration$;

do $migration$
declare source text := pg_get_functiondef('rpg9.operar(uuid,text,jsonb)'::regprocedure); patch record;
begin
    for patch in select * from (values
        ($old$'categoria', 'regras_formacao',$old$, $new$'categoria', 'regras_dado', 'regras_formacao',$new$, 1),
        ($old$        when 'regras_formacao'$old$, $new$        when 'regras_dado' then
            if jsonb_typeof(p_dados->'faces_dado') is distinct from 'number'
                or coalesce(p_dados->>'faces_dado','') !~ '^([3-9]|[1-9][0-9]{1,3})$' then
                raise exception 'Informe um número inteiro de faces entre 3 e 9.999.';
            end if;
            update rpg9.mesas set faces_dado=(p_dados->>'faces_dado')::integer where sala_id=p_sala;
        when 'regras_formacao'$new$, 1)
    ) as edits(old_text,new_text,occurrences) loop
        if length(source)-length(replace(source,patch.old_text,''))<>patch.occurrences*length(patch.old_text) then
            raise exception 'Confira a definição instalada de rpg9.operar(uuid,text,jsonb).';
        end if;
        source:=replace(source,patch.old_text,patch.new_text);
    end loop;
    execute source;
end $migration$;

create or replace function rpg9.dados_da_carta(p_carta rpg9.cartas,p_ficha rpg9.fichas,p_ajuste integer) returns jsonb
language sql set search_path = '' as $$
    select rpg9.dados_da_carta(p_carta,p_ficha,p_ajuste,rpg9.dado_faces(p_ficha.sala_id))
$$;
create or replace function rpg9.usar_cartas_interno(p_sala public.salas,p_dados jsonb,p_defesa_dir boolean) returns jsonb
language sql set search_path = '' as $$
    select rpg9.usar_cartas_interno(p_sala,p_dados,p_defesa_dir,null)
$$;
create or replace function rpg9.liberar_teste_direcionado(p_sala uuid,p_dados jsonb) returns jsonb
language sql set search_path = '' as $$
    select rpg9.liberar_teste_direcionado(p_sala,p_dados,rpg9.dado_faces(p_sala))
$$;

revoke all on function rpg9.dado_faces(uuid), rpg9.faces_da_acao(rpg9.acoes_cartas),
    rpg9.dados_da_carta(rpg9.cartas,rpg9.fichas,integer,integer),
    rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer),
    rpg9.liberar_teste_direcionado(uuid,jsonb,integer)
from public, anon, authenticated;
