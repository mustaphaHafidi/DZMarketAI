-- Fix the French label of the root vehicles category: "Vehicules" -> "Véhicules".
-- Single-row, guarded update (only touches the row if it still has the old
-- label), so re-running it is a no-op. `name` mirrors `name_fr` for every
-- category, so both are updated. The Arabic label is unchanged.
-- Rollback: update public.categories
--           set name = 'Vehicules', name_fr = 'Vehicules'
--           where slug = 'vehicles' and name_fr = U&'V\00E9hicules';
update public.categories
set name = U&'V\00E9hicules',
    name_fr = U&'V\00E9hicules'
where slug = 'vehicles'
  and parent_id is null
  and name_fr = 'Vehicules';
