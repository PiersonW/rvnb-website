-- Site types: one listing can offer different kinds of sites at different
-- prices, e.g. Sadona Farms: dry gravel sites free, 20-amp $10, 30-amp $20,
-- 50-amp $20. Guests pick a site type when they book.
--
-- partners.site_types is a JSON array, or null for a listing with one price:
--   [{"id":"s1","name":"50-amp hookup","count":1,"price":20}, ...]
-- price 0 = free (booked like a free stay: one night, no card).
--
-- A trigger keeps the old single-price columns in step, so the map, older app
-- builds and the admin page keep working:
--   spots_available = total sites, price_per_night = lowest paid price,
--   stay_type = 'paid' if any site costs money, else 'free'.

alter table public.partners
  add column if not exists site_types jsonb,
  add column if not exists max_nights integer;

alter table public.partners drop constraint if exists partners_max_nights_check;
alter table public.partners add constraint partners_max_nights_check
  check (max_nights is null or max_nights between 1 and 90);

alter table public.bookings
  add column if not exists site_type_id text,
  add column if not exists site_type_name text;

create or replace function public.rvnb_normalize_site_types()
returns trigger language plpgsql as $$
declare
  e jsonb;
  ids text[] := '{}';
  total int := 0;
  min_paid numeric;
  cleaned jsonb := '[]'::jsonb;
  v_id text; v_name text; v_count int; v_price numeric;
begin
  if new.site_types is null
     or jsonb_typeof(new.site_types) <> 'array'
     or jsonb_array_length(new.site_types) = 0 then
    new.site_types := null;
    return new;
  end if;
  if jsonb_array_length(new.site_types) > 12 then
    raise exception 'A listing can have up to 12 site types.';
  end if;

  for e in select * from jsonb_array_elements(new.site_types) loop
    v_id := nullif(trim(e->>'id'), '');
    v_name := nullif(trim(e->>'name'), '');
    begin
      v_count := (e->>'count')::int;
      v_price := round(coalesce((e->>'price')::numeric, 0), 2);
    exception when others then
      raise exception 'Each site type needs a number of sites and a price.';
    end;
    if v_id is null or v_name is null then
      raise exception 'Each site type needs a name.';
    end if;
    if v_id = any(ids) then
      raise exception 'Two site types have the same id.';
    end if;
    if v_count is null or v_count < 1 or v_count > 200 then
      raise exception 'Each site type needs at least 1 site.';
    end if;
    if v_price < 0 or v_price > 1000 then
      raise exception 'Site prices must be between $0 and $1,000.';
    end if;
    ids := ids || v_id;
    total := total + v_count;
    if v_price > 0 then
      min_paid := least(coalesce(min_paid, v_price), v_price);
    end if;
    cleaned := cleaned || jsonb_build_object(
      'id', left(v_id, 40), 'name', left(v_name, 60), 'count', v_count, 'price', v_price);
  end loop;

  new.site_types := cleaned;
  new.spots_available := total;
  new.price_per_night := min_paid;
  new.stay_type := case when min_paid is null then 'free' else 'paid' end;
  return new;
end $$;

-- Runs before the guard triggers' checks matter (it only touches price/spot
-- columns the host may already edit). Name sorts before trg_guard_*.
drop trigger if exists trg_a_normalize_site_types on public.partners;
create trigger trg_a_normalize_site_types
  before insert or update of site_types, spots_available, price_per_night, stay_type
  on public.partners
  for each row execute function public.rvnb_normalize_site_types();

-- Availability: per site type when the booking names one.
create or replace function public.check_spot_availability()
 returns trigger
 language plpgsql
as $function$
declare
  overlapping_count int;
  total_spots int;
  blocked_conflict int;
  v_site_types jsonb;
begin
  if new.status = 'cancelled' then
    return new;
  end if;

  select count(*) into blocked_conflict
  from blocked_dates
  where partner_id = new.partner_id
    and daterange(start_date, end_date) && daterange(new.check_in, new.check_out);

  if blocked_conflict > 0 then
    raise exception 'These dates are not available — the host has blocked them for this listing.';
  end if;

  select spots_available, site_types into total_spots, v_site_types
  from partners where id = new.partner_id;

  if new.site_type_id is not null then
    select (e->>'count')::int into total_spots
    from jsonb_array_elements(coalesce(v_site_types, '[]'::jsonb)) e
    where e->>'id' = new.site_type_id;
    if total_spots is null then
      raise exception 'That site type is no longer offered at this listing.';
    end if;

    select count(*) into overlapping_count
    from bookings
    where partner_id = new.partner_id
      and site_type_id = new.site_type_id
      and status <> 'cancelled'
      and id <> coalesce(new.id, '00000000-0000-0000-0000-000000000000'::uuid)
      and daterange(check_in, check_out) && daterange(new.check_in, new.check_out);

    if overlapping_count >= total_spots then
      raise exception 'No spots available for these dates — this site type is fully booked for the selected nights.';
    end if;
    return new;
  end if;

  select count(*) into overlapping_count
  from bookings
  where partner_id = new.partner_id
    and status <> 'cancelled'
    and id <> coalesce(new.id, '00000000-0000-0000-0000-000000000000'::uuid)
    and daterange(check_in, check_out) && daterange(new.check_in, new.check_out);

  if overlapping_count >= total_spots then
    raise exception 'No spots available for these dates — this listing is fully booked for the selected nights.';
  end if;

  return new;
end;
$function$;

-- Nights each site type is full (blocked dates come from
-- listing_unavailable_nights). Travelers can't read other people's bookings,
-- so this is SECURITY DEFINER and returns only dates and type ids.
create or replace function public.listing_site_full_nights(p_partner_id uuid)
returns table(site_type_id text, night date)
language sql stable security definer set search_path = public
as $$
  with types as (
    select e->>'id' as id, (e->>'count')::int as cnt
    from partners p, jsonb_array_elements(coalesce(p.site_types, '[]'::jsonb)) e
    where p.id = p_partner_id and p.status = 'approved'
  ),
  nights as (
    select generate_series(current_date - 1, current_date + 365, interval '1 day')::date as night
  )
  select t.id, n.night
  from types t cross join nights n
  where (
    select count(*) from bookings k
    where k.partner_id = p_partner_id
      and k.site_type_id = t.id
      and k.status <> 'cancelled'
      and n.night >= k.check_in and n.night < k.check_out
  ) >= t.cnt
  order by t.id, n.night
$$;

revoke all on function public.listing_site_full_nights(uuid) from public;
grant execute on function public.listing_site_full_nights(uuid) to anon, authenticated;
