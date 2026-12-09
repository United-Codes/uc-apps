declare
  l_synonym_count pls_integer;
begin
  select count(*)
    into l_synonym_count
    from all_synonyms
   where owner = 'PUBLIC'
     and synonym_name = 'RWS_REST_WS'
     and table_owner = sys_context('USERENV', 'CURRENT_USER')
     and table_name = 'RWS_REST_WS';

  if l_synonym_count > 0 then
    execute immediate 'drop public synonym rws_rest_ws';
  end if;
end;
/

DROP PACKAGE RWS_REST_WS;
