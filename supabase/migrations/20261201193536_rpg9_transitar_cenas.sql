-- Transfere personagens sem um intervalo entre os elencos e conserva a consulta às cenas anteriores.
create or replace function rpg9.gerir_cena(p_sala uuid,p_acao text,p_dados jsonb) returns uuid language plpgsql set search_path='' as $$
declare c rpg9.cenas; nome text:=trim(p_dados->>'nome'); ids uuid[]; mover uuid[]; origem rpg9.cenas; novo_estado text:=p_dados->>'estado';
begin
    if nome is null or length(nome) not between 1 and 100 then raise exception 'Dê um nome à cena (até 100 caracteres).'; end if;
    if novo_estado is null or novo_estado not in ('preparada','aberta','encerrada') then raise exception 'Escolha a situação da cena.'; end if;
    if jsonb_typeof(p_dados->'fichas') is distinct from 'array' then raise exception 'Escolha os participantes da cena.'; end if;
    ids:=array(select distinct value::uuid from jsonb_array_elements_text(p_dados->'fichas'));
    if exists(select from unnest(ids) a(id) where not exists(select from rpg9.fichas f where f.sala_id=p_sala and f.id=a.id and f.tipo<>'modelo')) then
        raise exception 'Escolha personagens desta mesa.'; end if;
    if p_acao='criar_cena' then
        insert into rpg9.sessoes(sala_id,titulo) values(p_sala,nome) returning id into c.id;
        insert into rpg9.cenas(id,sala_id,sessao_id,nome,inicio_preparo) select c.id,p_sala,sessao_ativa_id,nome,
            case when inicio_turnos_cartas is not null then 1 end from rpg9.mesas where sala_id=p_sala returning * into c;
    else
        select * into c from rpg9.cenas where id=(p_dados->>'id')::uuid and sala_id=p_sala and revisao=(p_dados->>'revisao')::int;
        if not found then raise exception 'A cena mudou. Reabra a edição para atualizar.'; end if;
        if c.estado<>'preparada' and novo_estado='preparada' then raise exception 'Encerre a cena para guardar seu histórico.'; end if;
    end if;
    if p_dados?'mover_de' then
        select * into origem from rpg9.cenas where id=(p_dados->>'mover_de')::uuid and sala_id=p_sala
            and estado='aberta' and revisao=(p_dados->>'revisao_origem')::int and id<>c.id and sessao_id is not distinct from c.sessao_id;
        if not found or p_acao<>'editar_cena' or c.estado<>'aberta' or novo_estado<>'aberta' or
            c.sessao_id is distinct from rpg9.sessao_ativa(p_sala) then raise exception 'A composição das cenas mudou. Abra a transferência novamente.'; end if;
        mover:=array(select distinct value::uuid from jsonb_array_elements_text(p_dados->'mover_fichas'));
        if cardinality(mover)=0 or not(ids @> mover) or exists(select from unnest(mover) f(id) where not exists(
            select from rpg9.elenco e where e.cena_id=origem.id and e.ficha_id=f.id and e.participa))
            then raise exception 'Escolha integrantes da cena de origem.'; end if;
        update rpg9.elenco set participa=false,visivel=false,reacao=false where cena_id=origem.id and ficha_id=any(mover);
        update rpg9.cenas set revisao=revisao+1,vez=case when exists(select from rpg9.fichas where id=any(mover) and dono_id=origem.vez) then null else vez end
            where id=origem.id;
    end if;
    if novo_estado='aberta' and exists(select from rpg9.elenco e join rpg9.cenas outra on outra.id=e.cena_id
        where e.sala_id=p_sala and e.ficha_id=any(ids) and e.participa and outra.id<>c.id and outra.estado='aberta'
        and outra.sessao_id is not distinct from c.sessao_id) then
        raise exception 'Uma ficha está em outra cena aberta. Retire-a do elenco anterior ou encerre aquela cena.'; end if;
    update rpg9.elenco set participa=false,visivel=false,reacao=false where cena_id=c.id and participa and not(ficha_id=any(ids));
    insert into rpg9.elenco as e(sala_id,cena_id,ficha_id,x,y) select p_sala,c.id,i,1200+((n-1)%7)*1250,8000-(((n-1)/7)%7)*1050
        from unnest(ids) with ordinality a(i,n) on conflict(cena_id,ficha_id) do update set participa=true,visivel=true where not e.participa;
    update rpg9.cenas set nome=trim(p_dados->>'nome'),estado=novo_estado,revisao=revisao+1,
        vez=case when novo_estado='aberta' and exists(select from rpg9.fichas f where f.id=any(ids) and f.dono_id=vez) then vez end
        where id=c.id;
    update rpg9.sessoes set titulo=nome where id=c.id;
    return c.id;
end;
$$;

create or replace function rpg9.ativar_sessao(p_sala uuid, p_acao text, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    v_sessao uuid := (p_dados->>'sessao_id')::uuid;
    v_titulo text := btrim(coalesce(p_dados->>'titulo', ''), E' \t\r\n');
begin
    if p_acao = 'criar_sessao' then
        if char_length(v_titulo) not between 1 and 120 then
            raise exception 'Digite um título para a sessão de até 120 caracteres.';
        end if;
        insert into rpg9.sessoes (sala_id, titulo) values (p_sala, v_titulo)
        returning id into v_sessao;
    elsif not (p_dados ? 'sessao_id') or (v_sessao is not null and not exists (
        select 1 from rpg9.sessoes where sala_id = p_sala and id = v_sessao and not exists(select from rpg9.cenas c where c.id=v_sessao)
    )) then
        raise exception 'Selecione uma sessão desta campanha.';
    end if;

    update rpg9.mesas set sessao_ativa_id = v_sessao where sala_id = p_sala;
    if p_acao='criar_sessao' and p_dados?'primeira_cena' then
        if not exists(select from public.salas where id=p_sala and modo='rpg9' and mestre_id=auth.uid()) then
            raise exception 'A primeira cena pode ser preparada pelo mestre do RPG 9.'; end if;
        perform rpg9.gerir_cena(p_sala,'criar_cena',jsonb_build_object('nome',p_dados->>'primeira_cena','estado','preparada','fichas','[]'::jsonb));
    end if;
    return v_sessao;
end;
$$;

create or replace function rpg9.informacoes_cenas(p_sala public.salas) returns jsonb language sql stable set search_path='' as $$
    select jsonb_build_object('cena_id',rpg9.cena_atual(),'pode_agir_cena',
      case when p_sala.mestre_id=auth.uid() then rpg9.cena_atual() is null or exists(select from rpg9.cenas where id=rpg9.cena_atual() and estado='aberta'
          and sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)) else rpg9.participa_cena(p_sala.id,auth.uid()) end,
      'cenas',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'nome',c.nome,'estado',c.estado,'revisao',c.revisao,'sessao_id',c.sessao_id,
          'minha',exists(select from rpg9.elenco e join rpg9.fichas f on f.id=e.ficha_id where e.cena_id=c.id and e.participa and f.dono_id=auth.uid()),
          'fichas',case when p_sala.mestre_id=auth.uid() then array(select ficha_id from rpg9.elenco where cena_id=c.id and participa order by ficha_id) end)
          order by c.criada_em,c.id) from rpg9.cenas c where c.sala_id=p_sala.id and (c.estado<>'preparada' or p_sala.mestre_id=auth.uid())),'[]'::jsonb),
      'acoes_recentes',coalesce((select jsonb_agg(to_jsonb(i) order by i.criada_em desc) from (
          select a.id,a.personagem,a.nome,a.turno,a.custo,a.dados,a.consequencia,a.situacao,a.criada_em,a.alvos from rpg9.acoes_cartas a
          where a.sala_id=p_sala.id and a.cena_id is not distinct from rpg9.cena_atual()
          and (a.cena_id is not null or a.sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)) and (a.situacao='pendente' or a.id in (
            select u.id from rpg9.acoes_cartas u where u.sala_id=p_sala.id and u.cena_id is not distinct from rpg9.cena_atual()
              and (u.cena_id is not null or u.sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)) order by u.criada_em desc limit 15))
       ) i),'[]'::jsonb));
$$;
