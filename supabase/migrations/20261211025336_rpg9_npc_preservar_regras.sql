-- A carta pode ter saído da mesa ou perdido o vínculo desde o cadastro.
-- O mestre ainda pode conservar a regra ao desativar e reativar o perfil.
do $$
declare
    def text:=pg_get_functiondef('rpg9.salvar_comportamento(rpg9.fichas,jsonb)'::regprocedure);
    antigo text:='if not exists(select from rpg9.cartas c where c.sala_id=f.sala_id';
begin
    if strpos(def,antigo)=0 then raise exception 'Definição inesperada da configuração de NPC'; end if;
    execute replace(def,antigo,$regra$if not exists(select from rpg9.comportamentos_npc b where b.ficha_id=f.id
            and b.regras @> jsonb_build_array(regra))
            and not exists(select from rpg9.cartas c where c.sala_id=f.sala_id$regra$);
end $$;
