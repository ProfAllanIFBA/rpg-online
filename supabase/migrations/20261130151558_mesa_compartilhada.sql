-- Os registros existentes de turnos, sessões e mídia passam a atender qualquer modo.
create schema mesa;
revoke all on schema mesa from public, anon, authenticated;

create function mesa.iniciar() returns trigger language plpgsql security definer set search_path = '' as $$
begin
    insert into rpg9.mesas(sala_id) values (new.id) on conflict do nothing;
    return new;
end;
$$;
create trigger iniciar_mesa after insert on public.salas for each row execute function mesa.iniciar();
insert into rpg9.mesas(sala_id) select id from public.salas on conflict do nothing;

create table mesa.fichas (
    id uuid primary key default gen_random_uuid(),
    sala_id uuid not null references public.salas(id) on delete cascade,
    dono_id uuid references auth.users(id) on delete cascade,
    nome text not null check (char_length(trim(nome)) between 1 and 80),
    notas text not null default '' check (char_length(notas) <= 16000),
    revisao integer not null default 1
);
create index fichas_genericas_sala on mesa.fichas(sala_id);
create index fichas_genericas_dono on mesa.fichas(dono_id) where dono_id is not null;
alter table mesa.fichas enable row level security;

-- A cena só consulta identificação e controle. As fichas completas seguem privadas.
create view mesa.personagens as
    select sala_id, id, dono_id, tipo, nome from rpg9.fichas where tipo in ('jogador','npc')
    union all
    select sala_id, id, dono_id, case when dono_id is null then 'npc' else 'jogador' end, dados->>'nome' from gurps.fichas
    union all
    select sala_id, id, dono_id, case when dono_id is null then 'npc' else 'jogador' end, nome from mesa.fichas;

alter table rpg9.pinos drop constraint pinos_sala_id_ficha_id_fkey,
    add foreign key (sala_id) references public.salas(id) on delete cascade;

-- As três fichas alimentam a mesma cena. Só mudanças visíveis invalidam o mapa.
create or replace function rpg9.atualizar_ficha_na_cena() returns trigger language plpgsql set search_path = '' as $$
declare
    v_visivel boolean;
begin
    if tg_op = 'UPDATE' then
        if tg_table_schema = 'gurps' then
            if old.dados->>'nome' is not distinct from new.dados->>'nome' and old.dono_id is not distinct from new.dono_id then return new; end if;
        elsif old.nome is not distinct from new.nome and old.dono_id is not distinct from new.dono_id then
            return new;
        end if;
    end if;
    select visivel into v_visivel from rpg9.pinos where sala_id = old.sala_id and ficha_id = old.id;
    if tg_op = 'DELETE' then
        delete from rpg9.pinos where sala_id = old.sala_id and ficha_id = old.id;
        update rpg9.midia set estado = 'excluir', apagar_depois = case when estado = 'envio'
            then greatest(now(), criada_em + interval '10 minutes') else now() end
        where sala_id = old.sala_id and ficha_id = old.id and estado <> 'excluir';
    end if;
    if v_visivel and exists(select from public.salas where id = old.sala_id) then
        perform rpg9.notificar_cena(old.sala_id);
    end if;
    if tg_op = 'DELETE' then return old; end if;
    return new;
end;
$$;

create trigger atualizar_pino_gurps before update of dados, dono_id or delete on gurps.fichas
for each row execute function rpg9.atualizar_ficha_na_cena();
create trigger atualizar_pino_generico before update of nome, dono_id or delete on mesa.fichas
for each row execute function rpg9.atualizar_ficha_na_cena();

-- Uma ação preparada é um modelo. Cada liberação cria uma execução independente na sessão.
create table mesa.acoes (
    id uuid primary key default gen_random_uuid(),
    sala_id uuid not null references public.salas(id) on delete cascade,
    modelo boolean not null,
    sessao_id uuid,
    foreign key (sala_id, sessao_id) references rpg9.sessoes(sala_id, id) on delete cascade,
    titulo text not null check (char_length(trim(titulo)) between 1 and 120),
    notas text not null default '' check (char_length(notas) <= 1000),
    quantidade integer not null check (quantidade between 1 and 20),
    faces integer not null check (faces between 2 and 1000000),
    bonus integer not null check (bonus between -9999 and 9999),
    jogadores uuid[] not null default '{}',
    rolaram uuid[] not null default '{}',
    encerrada boolean not null default false,
    resultado text not null default '' check (char_length(resultado) <= 500),
    criada_em timestamptz not null default now()
);
create index mesa_acoes_por_sessao on mesa.acoes(sala_id,modelo,sessao_id,criada_em desc);
alter table mesa.acoes enable row level security;


create or replace function rpg9.criar_sala(p_nome_sala text, p_nome_jogador text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala jsonb := public.criar_sala(p_nome_sala, p_nome_jogador);
    v_id uuid := (v_sala->>'id')::uuid;
begin
    update public.salas set modo = 'rpg9' where id = v_id;
    insert into rpg9.mesas (sala_id) values (v_id) on conflict do nothing;

    insert into rpg9.cartas (sala_id, nome, tipo, texto, pa, faixas, atributo, publica)
    values
        (v_id, 'Espada de ronda', 'Arma', 'Ataque com A. Um acerto atinge a FV. Pode aparar um golpe físico compatível com F a 0 PA. Se igualar ou superar o ataque, detém o golpe. Num 1 natural ao aparar, reduza cada faixa em 1, até 0. A lâmina fica inutilizada se a faixa média chegar a 0.', 2, array[2,4,6], 'F', true),
        (v_id, 'Arco de caça', 'Arma', 'Dispare com A contra a defesa pertinente. Um acerto atinge a FV. O disparo exige um alvo ao alcance e gasta uma flecha.', 1, array[2,3,5], 'F', true),
        (v_id, 'Escudo de ferro', 'Proteção', 'Defenda com F + 2 contra um golpe físico que alcance o escudo. Se bloquear, o dano atinge a estrutura, que começa em 15. Ao chegar a 0, o escudo quebra e o excedente atinge a FV. Num 1 natural na defesa, reduza o bônus em 1, até 0.', 0, null, null, true),
        (v_id, 'Gazuas ressonantes', 'Item', 'Encoste as hastes num mecanismo que produza vibrações e use P + 1 para identificar os encaixes. Se decifrar a trava e ela for o único obstáculo, abra-a. É preciso alcançar o mecanismo e distinguir seu sinal.', 1, null, null, true),
        (v_id, 'Último clique', 'Técnica', 'Uma vez por cena, depois de rolar com gazuas e antes de aplicar o efeito, some +1 ao total se puder ficar em silêncio por um instante.', null, null, null, true),
        (v_id, 'Chave da corrente', 'Item', 'No cadeado da balsa, a chave solta a corrente sem teste. É preciso chegar ao cadeado e ter uma mão livre. Em turnos, girá-la custa 1 PA.', 1, null, null, true),
        (v_id, 'Dreno mágico', 'Magia', 'Toque uma criatura com FE e dispute E contra sua resposta. Um acerto atinge a FE. Se houver perda, uma marca retém os pontos drenados. Em lugar seguro, alguém com E pode gastar 1 PA para apagar a marca. Uma noite de repouso recupera os pontos retidos, até o máximo.', 2, array[1,2,4], 'E', true),
        (v_id, 'Atar', 'Magia', 'Use E contra uma defesa que possa impedir o laço. Após acertar, role a potência. Se superar a FV atual do alvo, prenda seus pés até o fim do seu próximo turno. Um aliado ao alcance pode soltá-lo por 1 PA. A FV fica intacta.', 2, array[1,3,5], 'A', true),
        (v_id, 'Porta da casa de medição', 'Outro', 'F contra ND 7 força a porta, faz barulho e racha a travessa. A trava vibrante pode ser aberta em silêncio com ND 9. O mestre anuncia o custo de insistir antes de uma nova tentativa.', null, null, null, false),
        (v_id, 'Juramento de vigia', 'Técnica', 'Quando pedirem a chave sob risco para a população, defenda com D. Na cena da balsa, o mestre pede +4 de margem acumulada. Empatar ou perder encerra a tentativa de quem tomou a iniciativa.', null, null, null, false),
        (v_id, 'Remo ferrado', 'Arma', 'Em alcance próximo, ataque com A. Um acerto atinge a FV. Um escudo pode interceptar o golpe.', 1, array[2,3,4], 'F', false),
        (v_id, 'Sopro de brasa', 'Técnica', 'Escolha um alvo visível ao alcance do sopro e ataque com E. Um acerto atinge a FV e acende material seco que o sopro atingir.', 2, array[4,6,8], null, false);

    insert into rpg9.fichas (sala_id, tipo, nome, nivel, atributos, forcas, pa, pa_turno, notas)
    select v_id, s.tipo, s.nome, s.nivel, s.atributos::jsonb, jsonb_build_object(
        'FV', jsonb_build_object('maximo', s.fv, 'atual', s.fv, 'limite', null),
        'FM', jsonb_build_object('maximo', s.fm, 'atual', s.fm, 'limite', null),
        'FE', jsonb_build_object('maximo', s.fe, 'atual', s.fe, 'limite', null)
    ), s.pa, s.pa, s.notas
    from (values
        ('modelo', 'Sophia', 1, '{"F":0,"A":3,"V":0,"I":1,"P":2,"D":-1,"E":-1,"C":1,"S":1}', 8, 6, 4, 2,
            'Ladra. Procura uma passagem seca para os vizinhos.'),
        ('npc', 'Ivo', 1, '{"F":1,"A":1,"V":1,"I":0,"P":1,"D":2,"E":0,"C":0,"S":0}', 8, 8, 2, 2,
            'Vigia. Guarda a chave da corrente da balsa.'),
        ('npc', 'Ogro do vau', 2, '{"F":3,"A":1,"V":2,"I":-1,"P":1,"D":0,"E":0,"C":-1,"S":0}', 16, 4, 2, 2,
            'Barqueiro. Segura a balsa com uma mão e o remo com a outra.'),
        ('npc', 'Dragão das telhas', 8, '{"F":7,"A":3,"V":5,"I":5,"P":4,"D":4,"E":6,"C":-2,"S":2}', 46, 42, 28, 5,
            'Coleciona os sinos de bronze das aldeias que o desafiaram.')
    ) as s(tipo, nome, nivel, atributos, fv, fm, fe, pa, notas);

    insert into rpg9.vinculos (sala_id, ficha_id, carta_id)
    select v_id, f.id, c.id
    from (values
        ('Sophia', 'Gazuas ressonantes'), ('Sophia', 'Último clique'),
        ('Ivo', 'Juramento de vigia'), ('Ivo', 'Chave da corrente'),
        ('Ogro do vau', 'Remo ferrado'), ('Dragão das telhas', 'Sopro de brasa')
    ) as kit(personagem, carta)
    join rpg9.fichas f on f.sala_id = v_id and f.nome = kit.personagem
    join rpg9.cartas c on c.sala_id = v_id and c.nome = kit.carta;

    return v_sala || jsonb_build_object('modo', 'rpg9', 'papel', 'mestre');
end;
$$;

create or replace function rpg9.pode_ler_midia(p_caminho text)
returns boolean language sql stable security definer set search_path = '' as $$
    select exists (
        select 1 from rpg9.midia a
        join public.salas s on s.id = a.sala_id
        join public.participantes j on j.sala_id = s.id and j.usuario_id = auth.uid()
        left join mesa.personagens f on f.sala_id = a.sala_id and f.id = a.ficha_id
        left join rpg9.pinos p on p.sala_id = a.sala_id and p.ficha_id = a.ficha_id
        where a.caminho = p_caminho and a.estado = 'ativa'
          and (a.ficha_id is null or s.mestre_id = j.usuario_id or
               f.dono_id = j.usuario_id or p.visivel)
    );
$$;

create or replace function rpg9.estado_cena(p_sala uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
begin
    return jsonb_build_object(
        'revisao', (select cena_revisao from rpg9.mesas where sala_id = p_sala),
        'fundo', (select caminho from rpg9.midia where sala_id = p_sala and ficha_id is null and estado = 'ativa'),
        'pinos', coalesce((
            select jsonb_agg(jsonb_build_object(
                'id', f.id, 'nome', f.nome, 'tipo', f.tipo,
                'x', p.x, 'y', p.y, 'avatar', a.caminho,
                'movel', auth.uid() = v_sala.mestre_id or coalesce(auth.uid() = f.dono_id, false)
            ) order by f.nome, f.id)
            from rpg9.pinos p
            join mesa.personagens f on f.sala_id = p.sala_id and f.id = p.ficha_id
            left join rpg9.midia a on a.sala_id = p.sala_id and a.ficha_id = p.ficha_id and a.estado = 'ativa'
            where p.sala_id = p_sala and p.visivel
        ), '[]'::jsonb)
    );
end;
$$;

create or replace function rpg9.avatar(p_sala uuid, p_ficha uuid)
returns text language plpgsql stable security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
begin
    return (
        select a.caminho from rpg9.midia a
        join mesa.personagens f on f.sala_id = a.sala_id and f.id = a.ficha_id
        where a.sala_id = p_sala and a.ficha_id = p_ficha and a.estado = 'ativa'
          and (v_sala.mestre_id = auth.uid() or f.dono_id = auth.uid())
    );
end;
$$;

create or replace function rpg9.alterar_cena(p_sala uuid, p_acao text, p_dados jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala, true);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_id uuid;
    v_x integer;
    v_y integer;
    v_fichas uuid[];
    v_ocultos integer;
    v_revelados integer;
begin
    if jsonb_typeof(p_dados) is distinct from 'object' then
        raise exception 'Cena indisponível nesta sala.';
    end if;
    if p_acao = 'mover' then
        v_id := (p_dados->>'id')::uuid;
        v_x := (p_dados->>'x')::integer;
        v_y := (p_dados->>'y')::integer;
        if v_x is null or v_y is null or v_x not between 0 and 10000 or v_y not between 0 and 10000 then
            raise exception 'Posição fora da cena.';
        end if;
        if not exists (
            select 1 from rpg9.pinos p join mesa.personagens f on f.sala_id = p.sala_id and f.id = p.ficha_id
            where p.sala_id = p_sala and p.ficha_id = v_id and p.visivel
              and (v_mestre or f.dono_id = auth.uid())
        ) then
            raise exception 'Você só pode mover os seus personagens visíveis na cena.';
        end if;
        update rpg9.pinos set x = v_x, y = v_y
        where sala_id = p_sala and ficha_id = v_id and (x, y) <> (v_x, v_y);
        if found then
            return rpg9.notificar_cena(p_sala, jsonb_build_object('id', v_id, 'x', v_x, 'y', v_y));
        end if;
        return null;
    end if;

    if p_acao <> 'pinos' or p_acao is null or not v_mestre then
        raise exception 'Apenas o mestre escolhe os personagens da cena.';
    end if;
    if jsonb_typeof(p_dados->'fichas') is distinct from 'array' then
        raise exception 'Escolha os personagens da cena.';
    end if;
    v_fichas := array(select distinct value::uuid from jsonb_array_elements_text(p_dados->'fichas'));
    if exists (
        select 1 from unnest(v_fichas) t(id)
        where not exists (select 1 from mesa.personagens f
            where f.sala_id = p_sala and f.id = t.id and f.tipo in ('jogador', 'npc'))
    ) then
        raise exception 'Selecione fichas desta sala.';
    end if;

    update rpg9.pinos set visivel = false
    where sala_id = p_sala and visivel and not (ficha_id = any(v_fichas));
    get diagnostics v_ocultos = row_count;

    insert into rpg9.pinos as p (sala_id, ficha_id, x, y)
    select p_sala, id, 1400 + ((n - 1) % 7) * 1200,
        8100 - (((n - 1) / 7) % 7) * 1100
    from (select id, row_number() over (order by id)::integer n from unnest(v_fichas) t(id)) lista
    on conflict (sala_id, ficha_id) do update set visivel = true where not p.visivel;
    get diagnostics v_revelados = row_count;
    if v_ocultos + v_revelados > 0 then
        return rpg9.notificar_cena(p_sala);
    end if;
    return null;
end;
$$;

create or replace function public.rpg9_editar_midia(p_usuario uuid, p_sala uuid, p_ficha uuid, p_acao text, p_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala public.salas;
    v_arquivo rpg9.midia;
    v_trocou boolean;
begin
    if p_acao = 'cancelar' then
        update rpg9.midia set estado = 'excluir', apagar_depois = greatest(now(), criada_em + interval '10 minutes')
        where id = p_id and sala_id = p_sala and estado = 'envio' and editor_id = p_usuario;
        return null;
    end if;

    select s.* into v_sala from public.salas s
    where id = p_sala and exists (
        select 1 from public.participantes where sala_id = p_sala and usuario_id = p_usuario
    ) for update;
    if not found then raise exception 'Você não pertence a esta sala.'; end if;
    if (p_ficha is null and v_sala.mestre_id <> p_usuario) or
       (p_ficha is not null and not exists (
        select 1 from mesa.personagens where id = p_ficha and sala_id = p_sala
          and tipo in ('jogador','npc') and (dono_id = p_usuario or v_sala.mestre_id = p_usuario)
    )) then
        raise exception 'Você não pode editar esta imagem.';
    end if;

    if p_acao = 'reservar' then
        update rpg9.midia set estado = 'excluir', apagar_depois = now()
        where sala_id = p_sala and ficha_id is not distinct from p_ficha
          and estado = 'envio' and criada_em < now() - interval '10 minutes';
        if exists (select 1 from rpg9.midia where sala_id = p_sala
            and ficha_id is not distinct from p_ficha and estado = 'envio') then
            raise exception 'Já existe um envio em andamento para esta imagem.';
        end if;
        insert into rpg9.midia(sala_id, ficha_id, editor_id)
        values (p_sala, p_ficha, p_usuario) returning * into v_arquivo;
        return jsonb_build_object('id', v_arquivo.id, 'caminho', v_arquivo.caminho);
    end if;

    if p_acao = 'confirmar' then
        select * into v_arquivo from rpg9.midia where id = p_id and sala_id = p_sala
            and ficha_id is not distinct from p_ficha and editor_id = p_usuario and estado = 'envio'
            and criada_em >= now() - interval '10 minutes'
        for update;
        if not found then raise exception 'O envio expirou. Envie a imagem novamente.'; end if;
        if not exists (select 1 from storage.objects where bucket_id = 'rpg9-imagens' and name = v_arquivo.caminho) then
            raise exception 'O envio ainda não foi concluído.';
        end if;
    elsif p_acao <> 'remover' or p_acao is null then
        raise exception 'Ação de imagem desconhecida.';
    else
        update rpg9.midia
        set estado = 'excluir', apagar_depois = greatest(now(), criada_em + interval '10 minutes')
        where sala_id = p_sala and ficha_id is not distinct from p_ficha and estado = 'envio';
    end if;

    update rpg9.midia set estado = 'excluir', apagar_depois = now()
    where sala_id = p_sala and ficha_id is not distinct from p_ficha and estado = 'ativa';
    v_trocou := found;
    if p_acao = 'confirmar' then
        update rpg9.midia set estado = 'ativa' where id = v_arquivo.id;
        v_trocou := true;
    end if;
    if v_trocou and (p_ficha is null or exists (
        select 1 from rpg9.pinos where sala_id = p_sala and ficha_id = p_ficha and visivel
    )) then
        perform rpg9.notificar_cena(p_sala);
    end if;
    return jsonb_build_object('caminho', v_arquivo.caminho);
end;
$$;

create or replace function public.enviar_evento(p_sala uuid, p_tipo text, p_conteudo text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
    v_usuario uuid := auth.uid();
    v_sala public.salas;
    v_p public.participantes;
    v_evento uuid;
    v_sessao uuid;
    v_modo text;
    v_autorizado boolean;
begin
    if v_usuario is null then raise exception 'Usuario nao identificado'; end if;
    if p_tipo is null or p_tipo not in ('chat','dado') then raise exception 'Tipo de evento invalido'; end if;
    if p_conteudo is null or char_length(trim(p_conteudo)) not between 1 and 1000 then
        raise exception 'Conteudo invalido';
    end if;
    select * into v_sala from public.salas where id = p_sala for share;
    if not found then raise exception 'Sala inexistente ou acesso nao autorizado'; end if;
    select * into v_p from public.participantes where sala_id = p_sala and usuario_id = v_usuario;
    if not found then raise exception 'Usuario nao pertence a esta sala'; end if;
    if p_tipo = 'dado' and v_sala.modo = 'rpg9' then
        raise exception 'Use o d10 da mesa RPG 9.';
    end if;
    if v_usuario <> v_sala.mestre_id then
        v_modo := case p_tipo when 'chat' then v_sala.chat_modo else v_sala.dado_modo end;
        v_autorizado := case p_tipo when 'chat' then v_p.chat_autorizado else v_p.dado_autorizado end;
        if v_modo = 'bloqueado' or (v_modo = 'individual' and not v_autorizado) then
            raise exception 'Acao bloqueada pelo mestre';
        end if;
    end if;
    v_sessao := rpg9.sessao_ativa(p_sala);
    insert into public.eventos (sala, jogador, tipo, conteudo, usuario_id, sessao_rpg9_id)
    values (p_sala::text, v_p.nome, p_tipo, trim(p_conteudo), v_usuario, v_sessao)
    returning id into v_evento;
    return v_evento;
end;
$$;

create function mesa.estado(p_sala uuid,p_completo boolean default true) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    s public.salas := rpg9.acesso(p_sala);
    mestre boolean := s.mestre_id = auth.uid();
    m rpg9.mesas;
    fichas jsonb;
begin
    if s.modo = 'rpg9' then return rpg9.estado(p_sala); end if;
    select * into strict m from rpg9.mesas where sala_id=p_sala;
    if not p_completo then
        select coalesce(jsonb_agg(to_jsonb(f) order by lower(f.nome),f.id),'[]'::jsonb) into fichas
        from (select id,dono_id,nome,tipo from mesa.personagens where sala_id=p_sala and (mestre or dono_id=auth.uid())) f;
    elsif s.modo = 'gurps' then
        fichas := gurps.estado_da_mesa(p_sala)->'fichas';
    else
        select coalesce(jsonb_agg(to_jsonb(f)-'sala_id' order by lower(f.nome),f.id),'[]'::jsonb)
        into fichas from mesa.fichas f where f.sala_id=p_sala and (mestre or f.dono_id=auth.uid());
    end if;
    return jsonb_build_object('fichas_completas',p_completo,'modo',s.modo,'mestre',mestre,'eu',auth.uid(),'campanha',s.nome,
        'turno',m.turno,'vez',s.turno_usuario,'sessao_ativa_id',m.sessao_ativa_id,'fichas',fichas,
        'jogadores',coalesce((select jsonb_agg(jsonb_build_object('id',p.usuario_id,'nome',p.nome,'mestre',p.usuario_id=s.mestre_id)
            order by lower(p.nome)) from public.participantes p where p.sala_id=p_sala),'[]'::jsonb),
        'sessoes',coalesce((select jsonb_agg(jsonb_build_object('id',id,'titulo',titulo) order by created_at desc,id)
            from rpg9.sessoes where sala_id=p_sala),'[]'::jsonb),
        'efeitos',coalesce((select jsonb_agg(to_jsonb(e)-'sala_id' order by e.created_at desc) from (
            select t.*,case when fim_manual then 0 else greatest(0,duracao-(m.turno-inicio)) end as restam
            from rpg9.efeitos t where t.sala_id=p_sala order by (not fim_manual and duracao>m.turno-inicio) desc, created_at desc limit 100
        ) e),'[]'::jsonb),
        'tarefas',coalesce((select jsonb_agg(to_jsonb(a)-'sala_id' order by lower(a.titulo)) from mesa.acoes a
            where mestre and a.sala_id=p_sala and a.modelo),'[]'::jsonb),
        'acoes',coalesce((select jsonb_agg(to_jsonb(a)-'sala_id' order by a.encerrada,a.criada_em desc) from (
            select * from mesa.acoes where sala_id=p_sala and not modelo and sessao_id is not distinct from m.sessao_ativa_id
              and (mestre or auth.uid()=any(jogadores)) order by encerrada, criada_em desc limit 100) a),'[]'::jsonb)
    );
end;
$$;

create or replace function public.estado_da_mesa(p_sala uuid) returns jsonb language sql stable set search_path = ''
as $$ select mesa.estado(p_sala); $$;

create function public.mesa_resumo(p_sala uuid) returns jsonb language sql stable set search_path = ''
as $$ select mesa.estado(p_sala,false); $$;

create function public.mesa_ler_ficha(p_sala uuid,p_ficha uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    s public.salas := rpg9.acesso(p_sala);
    f jsonb;
begin
    if s.modo='gurps' then
        select to_jsonb(g)-'sala_id' into f from gurps.fichas g where sala_id=p_sala and id=p_ficha and
            (s.mestre_id=auth.uid() or dono_id=auth.uid());
    elsif s.modo='generico' then
        select to_jsonb(g)-'sala_id' into f from mesa.fichas g where sala_id=p_sala and id=p_ficha and
            (s.mestre_id=auth.uid() or dono_id=auth.uid());
    end if;
    if f is null then raise exception 'Esta ficha não está disponível para você.'; end if;
    return f;
end;
$$;

create function mesa.salvar_ficha(s public.salas, d jsonb) returns uuid language plpgsql set search_path = '' as $$
declare
    dono uuid := (d->>'dono_id')::uuid;
    ficha uuid := coalesce((d->>'id')::uuid,gen_random_uuid());
begin
    if s.modo <> 'generico' then raise exception 'Use a ficha do sistema desta sala.'; end if;
    if d->>'revisao' is null then
        if (s.mestre_id <> auth.uid() and dono is distinct from auth.uid()) or (dono is not null and not exists (
            select from public.participantes where sala_id=s.id and usuario_id=dono
        )) then raise exception 'Escolha um personagem que você controla.'; end if;
        insert into mesa.fichas(id,sala_id,dono_id,nome,notas) values(ficha,s.id,dono,trim(d->>'nome'),coalesce(d->>'notas',''));
    else
        update mesa.fichas set nome=trim(d->>'nome'),notas=coalesce(d->>'notas',''),revisao=revisao+1
        where sala_id=s.id and id=ficha and revisao=(d->>'revisao')::integer and (s.mestre_id=auth.uid() or dono_id=auth.uid());
        if not found then raise exception 'A ficha mudou ou está indisponível. Reabra a ficha para salvar.'; end if;
    end if;
    return ficha;
end;
$$;

create function mesa.operar(p_sala uuid,p_acao text,p_dados jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    s public.salas := rpg9.acesso(p_sala,true);
    d jsonb := p_dados;
    sessao uuid := rpg9.sessao_ativa(p_sala);
    ficha uuid;
    v_jogadores uuid[];
    acao mesa.acoes;
    dados int[];
    total int;
    evento jsonb;
begin
    if s.modo = 'rpg9' or jsonb_typeof(d) is distinct from 'object' then raise exception 'Ação indisponível nesta mesa.'; end if;
    if p_acao not in ('ficha','rolar_acao') and s.mestre_id <> auth.uid() then raise exception 'Apenas o mestre pode fazer isso.'; end if;
    if p_acao in ('liberar_acao','rolar_acao','encerrar_acao') and (not(d ? 'sessao_id') or (d->>'sessao_id')::uuid is distinct from sessao)
        then raise exception 'A sessão mudou. Confira a sessão ativa.'; end if;
    case p_acao
        when 'ficha' then ficha := mesa.salvar_ficha(s,d);
        when 'vez','avancar' then perform rpg9.controlar_turno(p_sala,p_acao,d);
        when 'efeito','encerrar_efeito' then perform rpg9.controlar_efeito(p_sala,p_acao,d);
        when 'criar_sessao','ativar_sessao' then ficha := rpg9.ativar_sessao(p_sala,p_acao,d);
        when 'preparar_acao','liberar_acao' then
            v_jogadores := array(select distinct value::uuid from jsonb_array_elements_text(d->'jogadores'));
            if p_acao='liberar_acao' and (cardinality(v_jogadores)=0 or exists(select from unnest(v_jogadores) j(id) where not exists(
                select from public.participantes where sala_id=p_sala and usuario_id=j.id))) then
                raise exception 'Selecione os participantes que farão a ação.';
            end if;
            insert into mesa.acoes(sala_id,modelo,sessao_id,titulo,notas,quantidade,faces,bonus,jogadores)
            values(p_sala,p_acao='preparar_acao',case when p_acao='liberar_acao' then sessao end,
                trim(d->>'titulo'),coalesce(d->>'notas',''),(d->>'quantidade')::int,(d->>'faces')::int,coalesce((d->>'bonus')::int,0),v_jogadores)
            returning id into ficha;
        when 'rolar_acao' then
            if s.mestre_id <> auth.uid() and s.turno_usuario is not null and s.turno_usuario <> auth.uid() then
                raise exception 'Aguarde a sua vez para esta ação.';
            end if;
            update mesa.acoes set rolaram=array_append(rolaram,auth.uid()) where id=(d->>'id')::uuid and sala_id=p_sala and not modelo
                and not encerrada and sessao_id is not distinct from sessao and auth.uid()=any(jogadores) and not auth.uid()=any(rolaram)
            returning * into acao;
            if not found then raise exception 'Esta ação já foi rolada, encerrada ou não foi liberada para você.'; end if;
            select array_agg(valor order by i), sum(valor) into dados,total from (
                select i,1+floor(random()*acao.faces)::int valor from generate_series(1,acao.quantidade) i
            ) rolagem;
            -- O envio verifica os bloqueios de dados. Uma recusa reverte também a marca da rolagem.
            ficha := public.enviar_evento(p_sala,'dado',format('🎲 %s · %sd%s%s → [%s]%s = %s',acao.titulo,acao.quantidade,
                acao.faces,rpg9.notacao_bonus(acao.bonus),array_to_string(dados,' + '),rpg9.notacao_bonus(acao.bonus),total+acao.bonus));
            select to_jsonb(e) into evento from public.eventos e where e.id=ficha;
        when 'encerrar_acao' then
            update mesa.acoes set encerrada=true,resultado=coalesce(d->>'resultado','')
            where sala_id=p_sala and id=(d->>'id')::uuid and not modelo and not encerrada and sessao_id is not distinct from sessao;
            if not found then raise exception 'A ação já foi encerrada ou mudou de sessão.'; end if;
        else raise exception 'Ação de mesa desconhecida.';
    end case;
    perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||p_sala::text,true);
    return jsonb_build_object('id',ficha,'evento',evento);
end;
$$;

create function public.mesa_operar(p_sala uuid,p_acao text,p_dados jsonb)
returns jsonb language sql set search_path = '' as $$ select mesa.operar(p_sala,p_acao,p_dados); $$;
create function public.mesa_enviar_evento(p_sala uuid,p_tipo text,p_conteudo text,p_sessao uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
    evento uuid := public.enviar_evento(p_sala,p_tipo,p_conteudo);
begin
    if rpg9.sessao_ativa(p_sala) is distinct from p_sessao then raise exception 'A sessão mudou. Confira o chat antes de enviar.'; end if;
    return evento;
end;
$$;

-- GURPS mantém a revisão otimista e avisa as outras telas apenas quando a gravação termina.
create function mesa.notificar_ficha() returns trigger language plpgsql set search_path = '' as $$
begin
    perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||new.sala_id::text,true);
    return new;
end;
$$;
create trigger ficha_gurps_salva after insert or update on gurps.fichas for each row execute function mesa.notificar_ficha();

revoke all on all tables in schema mesa from public, anon, authenticated;
revoke execute on all functions in schema mesa from public, anon, authenticated;
revoke execute on function public.mesa_resumo(uuid),public.mesa_ler_ficha(uuid,uuid),public.mesa_operar(uuid,text,jsonb), public.mesa_enviar_evento(uuid,text,text,uuid) from public, anon, authenticated;
grant usage on schema mesa to authenticated;
grant execute on function mesa.estado(uuid,boolean), mesa.operar(uuid,text,jsonb),
    public.mesa_resumo(uuid),public.mesa_ler_ficha(uuid,uuid),public.mesa_operar(uuid,text,jsonb), public.mesa_enviar_evento(uuid,text,text,uuid) to authenticated;
