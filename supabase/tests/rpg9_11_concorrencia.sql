-- Piloto instalado, cena ainda aberta e Baú da chave fechado.
-- Executar em duas conexões independentes, com menos de quatro segundos de intervalo.
-- O primeiro pedido mantém o bloqueio até COMMIT. O segundo usa a mesma revisão.
begin;
create temporary table resultado11(inicio timestamptz, fim timestamptz, desfecho text) on commit drop;
do $$
declare
    o rpg9.objetos_cena; f rpg9.fichas; inicio timestamptz:=clock_timestamp(); desfecho text;
begin
    select objeto.* into strict o from rpg9.objetos_cena objeto
    join rpg9.cenas c on c.id=objeto.cena_id join public.salas s on s.id=c.sala_id
    where s.nome='Laboratório de Testes' and c.nome='Etapa 11 · Câmara do tesouro' and objeto.nome='Baú da chave';
    select * into strict f from rpg9.fichas where sala_id=o.sala_id and nome='Allan1' and tipo='jogador';
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    begin
        set local role authenticated;
        perform public.rpg9_na_cena(o.sala_id,o.cena_id,'rpg9_operar',jsonb_build_object('p_acao','interagir_objeto',
            'p_dados',jsonb_build_object('cena_id',o.cena_id,'sessao_id',o.sessao_id,'id',o.id,'revisao',1,'solucao',0,'ficha_id',f.id)));
        reset role;
        desfecho:='abriu';
        perform pg_sleep(4);
    exception when raise_exception then
        if strpos(sqlerrm,'O objeto mudou')=0 then raise; end if;
        desfecho:='revisão recusada';
    end;
    insert into resultado11 values(inicio,clock_timestamp(),desfecho);
end $$;
select pg_backend_pid() conexao, * from resultado11;
commit;
