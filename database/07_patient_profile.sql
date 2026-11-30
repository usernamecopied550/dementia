-- 30 November 2026: reference only; DO NOT run on existing database.
ALTER TABLE public.profiles ADD COLUMN age integer CHECK (age BETWEEN 0 AND 120), ADD COLUMN condition text;

-- Both overloads currently exist. Review with teammate before consolidation.
CREATE OR REPLACE FUNCTION public.update_patient_profile(p_full_name text, p_age integer, p_condition text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
    linked_patient_id uuid;
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM public.profiles
        WHERE id = auth.uid()
        AND role = 'caregiver'
    ) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT patient_id
    INTO linked_patient_id
    FROM public.caregiver_patients
    WHERE caregiver_id = auth.uid();

    IF linked_patient_id IS NULL THEN
        RAISE EXCEPTION 'No linked patient';
    END IF;

    IF p_full_name IS NULL OR trim(p_full_name) = '' THEN
        RAISE EXCEPTION 'Name cannot be empty';
    END IF;

    IF p_age IS NOT NULL
        AND (p_age < 0 OR p_age > 120) THEN
        RAISE EXCEPTION 'Invalid age';
    END IF;

    UPDATE public.profiles
    SET full_name = trim(p_full_name),
        age = p_age,
        condition = NULLIF(trim(p_condition), '')
    WHERE id = linked_patient_id
    AND role = 'patient';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Patient not found';
    END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION public.update_patient_profile(p_patient_id uuid, p_full_name text, p_age integer, p_condition text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- Only the caregiver linked to this patient may edit
  if not exists (
    select 1 from caregiver_patients cp
    where cp.caregiver_id = auth.uid()
      and cp.patient_id = p_patient_id
  ) then
    raise exception 'You are not linked to this patient.';
  end if;

  -- Only these 3 fields can change
  update profiles
  set full_name = p_full_name,
      age       = p_age,
      condition = p_condition
  where id = p_patient_id;
end;
$function$;

REVOKE ALL ON FUNCTION public.update_patient_profile(text, integer, text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_patient_profile(text, integer, text) TO authenticated, service_role;
REVOKE ALL ON FUNCTION public.update_patient_profile(uuid, text, integer, text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_patient_profile(uuid, text, integer, text) TO anon, authenticated, service_role;
