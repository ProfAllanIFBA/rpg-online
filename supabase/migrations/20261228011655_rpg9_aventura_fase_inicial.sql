-- A configuração do chefe e a entrada em combate são momentos distintos.
-- Revisão 0 fica reservada até haver contexto de execução na sessão ativa.
do $instalar$
declare fn text:=pg_get_functiondef('rpg9.aventura_instalar(uuid,jsonb,text)'::regprocedure);
 trecho text:=$orig$when 'chefes' then d:=d||'{"atual":1}';$orig$;
begin
 if strpos(fn,trecho)=0 then raise exception 'Confira o mapeamento de fases.'; end if;
 execute replace(fn,trecho,$alterado$when 'chefes' then
     perform rpg9.validar_fases(f,d->'fases','[]') from rpg9.fichas f where f.id=(d->>'ficha_id')::uuid and f.sala_id=s;
     d:=d||'{"atual":1,"revisao":0}';$alterado$);
end $instalar$;

create function rpg9.aventura_entrada_chefe() returns trigger language plpgsql set search_path='' as $$
declare c uuid; anterior text:=current_setting('rpg9.cena',true); f uuid;
begin
 if tg_table_name='elenco' then c:=new.cena_id; else c:=new.id; end if;
 for f in select h.ficha_id from rpg9.chefes h join rpg9.cenas z on z.id=h.cena_id
   join rpg9.elenco e on e.cena_id=z.id and e.ficha_id=h.ficha_id
   where h.sala_id=new.sala_id and h.cena_id=c and h.revisao=0 and e.participa and z.estado='aberta'
   and z.sessao_id is not distinct from rpg9.sessao_ativa(z.sala_id)
   for update of h
 loop
   perform set_config('rpg9.cena',c::text,true);
   perform rpg9.aplicar_fase(f,1,'entrada da aventura',null,true);
   perform set_config('rpg9.cena',coalesce(anterior,''),true);
 end loop;
 return new;
end $$;
revoke all on function rpg9.aventura_entrada_chefe() from public,anon,authenticated;
create trigger aventura_entrada_chefe after update of estado on rpg9.cenas
 for each row when (old.estado='preparada' and new.estado='aberta') execute function rpg9.aventura_entrada_chefe();
create trigger aventura_elenco_chefe after insert or update of participa on rpg9.elenco
 for each row when (new.participa) execute function rpg9.aventura_entrada_chefe();

-- A mídia da instância segue o ciclo da cópia local. O módulo mantém seu próprio arquivo.
create function rpg9.aventura_limpar_anexo() returns trigger language plpgsql set search_path='' as $$
begin
 delete from rpg9.aventura_arquivos where id=old.id;
 return old;
end $$;
revoke all on function rpg9.aventura_limpar_anexo() from public,anon,authenticated;
create trigger aventura_limpar_midia after delete on rpg9.midia for each row when (substr(old.id::text,15,1)='8')
 execute function rpg9.aventura_limpar_anexo();
create trigger aventura_limpar_ambientacao after delete on rpg9.ambientacao_arquivos for each row when (substr(old.id::text,15,1)='8')
 execute function rpg9.aventura_limpar_anexo();
