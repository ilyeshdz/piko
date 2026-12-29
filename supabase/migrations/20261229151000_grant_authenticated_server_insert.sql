-- Piko creates servers with the authenticated user's owner_id. Keep RLS
-- enabled; this grant only supplies the table privilege checked before RLS.
grant insert on table public.servers to authenticated;
