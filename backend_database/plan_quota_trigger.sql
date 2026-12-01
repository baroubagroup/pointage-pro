-- Contrôle atomique au niveau base de données du quota de collaborateurs actifs selon le forfait Watillo
-- Starter (1-5) : 5 collaborateurs actifs max
-- Croissance (6-15) : 15 collaborateurs actifs max
-- Illimité (16+) : sans plafond

CREATE OR REPLACE FUNCTION public.enforce_watillo_employee_quota()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  v_sec JSONB;
  v_plan TEXT;
  v_range TEXT;
  v_limit INTEGER := NULL;
  v_active_count INTEGER := 0;
BEGIN
  -- Vérifier uniquement lors d'une création active ou réactivation
  IF NEW.is_active IS DISTINCT FROM TRUE THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' AND OLD.is_active IS TRUE AND NEW.org_id = OLD.org_id THEN
    RETURN NEW;
  END IF;

  SELECT security_config INTO v_sec
  FROM public.pointage_organizations
  WHERE id = NEW.org_id;

  IF v_sec IS NULL THEN
    RETURN NEW;
  END IF;

  v_plan := COALESCE(v_sec->>'subscription_plan', '');
  v_range := COALESCE(v_sec->>'employee_range', '');

  IF (v_sec ? 'max_employees') AND (v_sec->>'max_employees') ~ '^[0-9]+$' THEN
    v_limit := (v_sec->>'max_employees')::INTEGER;
  ELSIF v_plan = 'starter' OR v_range = '1-5' THEN
    v_limit := 5;
  ELSIF v_plan = 'croissance' OR v_range = '6-15' THEN
    v_limit := 15;
  ELSE
    v_limit := NULL;
  END IF;

  IF v_limit IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT COUNT(*) INTO v_active_count
  FROM public.pointage_employees
  WHERE org_id = NEW.org_id
    AND is_active = TRUE
    AND (TG_OP = 'INSERT' OR id <> NEW.id);

  IF v_active_count >= v_limit THEN
    RAISE EXCEPTION 'WATILLO_QUOTA_EXCEEDED: Plafond du forfait atteint (% / % collaborateurs actifs). Passez au forfait supérieur dans Paramètres.', v_active_count, v_limit
      USING ERRCODE = 'P0001';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_enforce_watillo_employee_quota ON public.pointage_employees;
CREATE TRIGGER trg_enforce_watillo_employee_quota
BEFORE INSERT OR UPDATE ON public.pointage_employees
FOR EACH ROW
EXECUTE FUNCTION public.enforce_watillo_employee_quota();
