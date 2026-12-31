-- Kedai serbaneka selepas tempat makan.
--
-- The owner's branch lists bring some 2,100 convenience stores, most open 24
-- hours. They stay on the map, in every list and in every count, but in the
-- lists "near me", breakfast, lunch and midnight a stall or a restaurant
-- comes first. The spin already leaves them out.
begin;

do $do$
declare r record; v_text text; v_n integer;
begin
  for r in select * from (values
    ('own_data_nearby_v1',$a$'source',s.confidence<0.6$a$,$b$'source',s.confidence<0.6 or s.primary_category='Kedai serbaneka'$b$),
    ('own_data_meal_v1',$a$order by n.metres,$a$,$b$order by (n.primary_category='Kedai serbaneka'),n.metres,$b$)
  ) as t(name,old,new) loop
    select pg_get_functiondef(p.oid) into strict v_text from pg_proc p where p.pronamespace='public'::regnamespace and p.proname=r.name;
    v_n := (length(v_text)-length(replace(v_text,r.old,'')))/length(r.old);
    if v_n<>1 then raise exception '% has % times: %',r.name,v_n,r.old; end if;
    execute replace(v_text,r.old,r.new);
  end loop;
end $do$;

notify pgrst,'reload schema';
commit;
