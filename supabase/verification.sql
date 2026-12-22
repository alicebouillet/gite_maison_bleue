-- Vérification des protections de la base.
-- Lecture seule : ne modifie rien et n'affiche aucune donnée de voyageur,
-- seulement la structure des tables et les règles d'accès.
-- À coller dans Supabase → SQL Editor → New query → Run.

select rubrique, objet, detail
from (
  select 1 as ordre, 'table' as rubrique, c.relname::text as objet,
         case when c.relrowsecurity then 'RLS activée' else 'RLS DÉSACTIVÉE' end as detail
  from pg_class c
  where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p')

  union all
  select 2, 'colonne', table_name || '.' || column_name,
         data_type || case when is_nullable = 'NO' then ', obligatoire' else '' end
           || coalesce(', défaut ' || column_default, '')
  from information_schema.columns
  where table_schema = 'public'

  union all
  select 3, 'contrainte', conrelid::regclass::text || '.' || conname, pg_get_constraintdef(oid)
  from pg_constraint
  where connamespace = 'public'::regnamespace and conrelid <> 0

  union all
  select 4, 'règle', tablename || '.' || policyname,
         permissive || ' ' || cmd || ' pour ' || array_to_string(roles, ', ')
           || ' ; using: ' || coalesce(qual, '—')
           || ' ; with check: ' || coalesce(with_check, '—')
  from pg_policies
  where schemaname = 'public'

  union all
  select 5, 'droits', c.relname || ' → ' || r.role,
         concat_ws(', ',
           case when has_any_column_privilege(r.role, c.oid, 'select') then 'lire' end,
           case when has_any_column_privilege(r.role, c.oid, 'insert') then 'ajouter' end,
           case when has_any_column_privilege(r.role, c.oid, 'update') then 'modifier' end,
           case when has_table_privilege(r.role, c.oid, 'delete') then 'supprimer' end)
  from pg_class c cross join (values ('anon'), ('authenticated')) as r(role)
  where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'v', 'm')

  union all
  select 6, 'vue', c.relname::text,
         coalesce(array_to_string(c.reloptions, ', ') || ' ; ', '') || pg_get_viewdef(c.oid)
  from pg_class c
  where c.relnamespace = 'public'::regnamespace and c.relkind in ('v', 'm')

  union all
  select 7, 'fonction', p.oid::regprocedure::text,
         case when p.prosecdef then 'security definer' else 'security invoker' end
           || case when has_function_privilege('anon', p.oid, 'execute')
                   then ', appelable par les visiteurs' else '' end
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace

  union all
  select 8, 'déclencheur', tgrelid::regclass::text || '.' || tgname, pg_get_triggerdef(t.oid)
  from pg_trigger t join pg_class c on c.oid = t.tgrelid
  where c.relnamespace = 'public'::regnamespace and not t.tgisinternal
) as inventaire
order by ordre, objet;
