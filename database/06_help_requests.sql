-- 30 November 2026: reference only; DO NOT run on existing database.
-- Reconstructed from verified columns and metadata; not tested as a migration.
CREATE TABLE public.help_requests (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 patient_id uuid NOT NULL,
 caregiver_id uuid NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now(),
 acknowledged_at timestamptz,
 CONSTRAINT help_requests_linked_pair FOREIGN KEY (caregiver_id, patient_id) REFERENCES public.caregiver_patients(caregiver_id, patient_id) ON DELETE CASCADE
);
ALTER TABLE public.help_requests ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Caregivers can acknowledge help requests" ON public.help_requests FOR UPDATE TO authenticated
 USING ((caregiver_id = auth.uid()))
 WITH CHECK (((caregiver_id = auth.uid()) AND (acknowledged_at IS NOT NULL)));

CREATE POLICY "Caregivers can view their help requests" ON public.help_requests FOR SELECT TO authenticated
 USING ((caregiver_id = auth.uid()));

CREATE POLICY "Patients can send help requests" ON public.help_requests FOR INSERT TO authenticated
 WITH CHECK (((patient_id = auth.uid()) AND (acknowledged_at IS NULL) AND (EXISTS ( SELECT 1
   FROM caregiver_patients cp
  WHERE ((cp.patient_id = auth.uid()) AND (cp.caregiver_id = help_requests.caregiver_id))))));

CREATE POLICY "Patients can view their help requests" ON public.help_requests FOR SELECT TO authenticated
 USING ((patient_id = auth.uid()));

REVOKE ALL ON public.help_requests FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.help_requests TO authenticated;
GRANT INSERT (patient_id, caregiver_id) ON public.help_requests TO authenticated;
GRANT UPDATE (acknowledged_at) ON public.help_requests TO authenticated;
GRANT ALL ON public.help_requests TO service_role;

CREATE OR REPLACE FUNCTION public.set_help_acknowledged_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
    IF OLD.acknowledged_at IS NOT NULL THEN
        NEW.acknowledged_at := OLD.acknowledged_at;
    ELSIF NEW.acknowledged_at IS NOT NULL THEN
        NEW.acknowledged_at := now();
    END IF;

    RETURN NEW;
END;
$function$;
GRANT EXECUTE ON FUNCTION public.set_help_acknowledged_at() TO PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER set_help_acknowledged_at_trigger BEFORE UPDATE OF acknowledged_at ON public.help_requests FOR EACH ROW EXECUTE FUNCTION public.set_help_acknowledged_at();
CREATE UNIQUE INDEX one_pending_help_request ON public.help_requests (patient_id, caregiver_id) WHERE acknowledged_at IS NULL;
ALTER PUBLICATION supabase_realtime ADD TABLE public.help_requests;
