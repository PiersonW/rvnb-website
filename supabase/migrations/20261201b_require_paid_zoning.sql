-- Apply ONLY after the RVnB app update with the paid-stay checkbox is live
-- (older app builds don't send paid_zoning_confirmed_at).
--
-- A listing can't become paid, or change its price, unless the host has
-- confirmed that paid overnight RV parking is allowed at that location.
-- Existing paid listings keep working; the host confirms on their next edit.

create or replace function public.require_paid_zoning_confirmation()
returns trigger language plpgsql as $$
begin
  if new.stay_type = 'paid' and new.paid_zoning_confirmed_at is null
     and (tg_op = 'INSERT'
          or old.stay_type is distinct from new.stay_type
          or old.price_per_night is distinct from new.price_per_night) then
    raise exception 'To charge for stays, confirm that paid overnight RV parking is allowed at this location.';
  end if;
  return new;
end $$;

drop trigger if exists partners_require_paid_zoning on public.partners;
create trigger partners_require_paid_zoning
  before insert or update on public.partners
  for each row execute function public.require_paid_zoning_confirmation();

alter table public.partners alter column stay_type set default 'free';
