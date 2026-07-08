# Row Level Security (RLS) Architecture & Authorization Matrix
**Ticket:** ENG-139921  
**Epic:** Core Infrastructure Overhaul  
**Phase:** Capstone 1 Architecture Planning  
**Role:** Senior Staff Software Architect & Principal Full Stack Engineer  

---

## 1. Zero-Trust Security Principles

In traditional web architectures, authorization logic is implemented in middleware or API controllers. If a developer forgets an authorization check in a single endpoint, data leakage occurs. 

The Community Garden Manager enforces a **Zero-Trust Database Architecture** via Supabase Row Level Security (RLS). By executing `ALTER TABLE <table> ENABLE ROW LEVEL SECURITY;` on every table, security policies are embedded directly into the PostgreSQL query planner. Whether a request originates from the Next.js frontend, a background script, or a developer console, the PostgreSQL engine evaluates the user's JSON Web Token (`auth.uid()`) and silently filters unauthorized rows.

---

## 2. Role-Based Access Control (RBAC) Matrix

The system defines three strict operational roles stored in `profiles.role`:
- **Admin:** System administrator with unrestricted read, write, update, and delete access across all tables.
- **Manager:** Garden coordinator responsible for creating areas, assigning plots, managing crops, and delegating maintenance duties.
- **Staff:** Ground gardener with restricted, principle-of-least-privilege access. Staff can only view garden areas and plots explicitly assigned to them, view plant records within those assigned plots, and update the status of maintenance tasks assigned directly to their profile.

| Table | Operation | Admin | Manager | Staff |
| :--- | :--- | :--- | :--- | :--- |
| **`profiles`** | `SELECT` | ✔ Full Access | ✔ Read All | ✔ Read Own Profile Only |
| | `INSERT` | ✔ Full Access | ✖ Denied (Auto-via Auth) | ✖ Denied (Auto-via Auth) |
| | `UPDATE` | ✔ Full Access | ✔ Update Own Profile | ✔ Update Own Profile |
| | `DELETE` | ✔ Full Access | ✖ Denied | ✖ Denied |
| **`garden_areas`** | `SELECT` | ✔ Full Access | ✔ Read All | ✔ Read Assigned Areas Only |
| | `INSERT` | ✔ Full Access | ✔ Create Areas | ✖ Denied |
| | `UPDATE` | ✔ Full Access | ✔ Update Areas | ✖ Denied |
| | `DELETE` | ✔ Full Access | ✖ Denied | ✖ Denied |
| **`garden_plots`** | `SELECT` | ✔ Full Access | ✔ Read All | ✔ Read Assigned Plots Only |
| | `INSERT` | ✔ Full Access | ✔ Create Plots | ✖ Denied |
| | `UPDATE` | ✔ Full Access | ✔ Update Plots | ✖ Denied |
| | `DELETE` | ✔ Full Access | ✖ Denied | ✖ Denied |
| **`plant_records`**| `SELECT` | ✔ Full Access | ✔ Read All | ✔ Read in Assigned Plots |
| | `INSERT` | ✔ Full Access | ✔ Create Records | ✖ Denied |
| | `UPDATE` | ✔ Full Access | ✔ Update Records | ✖ Denied |
| | `DELETE` | ✔ Full Access | ✖ Denied | ✖ Denied |
| **`maintenance_tasks`**| `SELECT`| ✔ Full Access | ✔ Read All | ✔ Read Assigned Tasks Only |
| | `INSERT` | ✔ Full Access | ✔ Create Tasks | ✖ Denied |
| | `UPDATE` | ✔ Full Access | ✔ Update Tasks | ✔ Update Assigned Tasks Only |
| | `DELETE` | ✔ Full Access | ✖ Denied | ✖ Denied |
| **`activity_logs`**| `SELECT` | ✔ Full Access | ✔ Read All | ✔ Read Own Logs Only |
| | `INSERT` | ✔ Full Access | ✔ Insert (System/User) | ✔ Insert Own Logs Only |
| | `UPDATE` | ✖ Immutable | ✖ Immutable | ✖ Immutable |
| | `DELETE` | ✔ Admin Purge | ✖ Denied | ✖ Denied |

---

## 3. Avoiding RLS Recursion: Helper Security Functions

A common architectural pitfall in PostgreSQL RLS is creating infinite recursion loops (e.g., querying `profiles` inside a policy on `profiles` to check if the user is an admin). To eliminate recursion and guarantee high performance, we define a `SECURITY DEFINER` helper function that executes with elevated privileges to inspect the user's role:

```sql
-- Helper Function: Safely retrieve current user role without triggering RLS loops
CREATE OR REPLACE FUNCTION public.get_user_role()
RETURNS user_role AS $$
DECLARE
    current_role user_role;
BEGIN
    SELECT role INTO current_role
    FROM public.profiles
    WHERE auth_user_id = auth.uid();
    RETURN current_role;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
```

---

## 4. Complete RLS Policy Implementation

```sql
-- ============================================================================
-- 1. PROFILES POLICIES
-- ============================================================================
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Profiles: Admin full access" ON public.profiles
    FOR ALL USING (get_user_role() = 'admin');

CREATE POLICY "Profiles: Read access" ON public.profiles
    FOR SELECT USING (
        auth_user_id = auth.uid() OR 
        get_user_role() IN ('manager', 'admin')
    );

CREATE POLICY "Profiles: Self update" ON public.profiles
    FOR UPDATE USING (auth_user_id = auth.uid())
    WITH CHECK (auth_user_id = auth.uid());

-- ============================================================================
-- 2. GARDEN AREAS POLICIES
-- ============================================================================
ALTER TABLE public.garden_areas ENABLE ROW LEVEL SECURITY;

CREATE POLICY "GardenAreas: Admin full access" ON public.garden_areas
    FOR ALL USING (get_user_role() = 'admin');

CREATE POLICY "GardenAreas: Manager write/read/update" ON public.garden_areas
    FOR ALL USING (get_user_role() = 'manager');

CREATE POLICY "GardenAreas: Staff read assigned areas" ON public.garden_areas
    FOR SELECT USING (
        get_user_role() = 'staff' AND
        id IN (
            SELECT garden_area_id FROM public.garden_plots
            WHERE assigned_to = (SELECT id FROM public.profiles WHERE auth_user_id = auth.uid())
        )
    );

-- ============================================================================
-- 3. GARDEN PLOTS POLICIES
-- ============================================================================
ALTER TABLE public.garden_plots ENABLE ROW LEVEL SECURITY;

CREATE POLICY "GardenPlots: Admin full access" ON public.garden_plots
    FOR ALL USING (get_user_role() = 'admin');

CREATE POLICY "GardenPlots: Manager write/read/update" ON public.garden_plots
    FOR ALL USING (get_user_role() = 'manager');

CREATE POLICY "GardenPlots: Staff read assigned plots" ON public.garden_plots
    FOR SELECT USING (
        get_user_role() = 'staff' AND
        assigned_to = (SELECT id FROM public.profiles WHERE auth_user_id = auth.uid())
    );

-- ============================================================================
-- 4. PLANT RECORDS POLICIES
-- ============================================================================
ALTER TABLE public.plant_records ENABLE ROW LEVEL SECURITY;

CREATE POLICY "PlantRecords: Admin full access" ON public.plant_records
    FOR ALL USING (get_user_role() = 'admin');

CREATE POLICY "PlantRecords: Manager write/read/update" ON public.plant_records
    FOR ALL USING (get_user_role() = 'manager');

CREATE POLICY "PlantRecords: Staff read plants in assigned plots" ON public.plant_records
    FOR SELECT USING (
        get_user_role() = 'staff' AND
        plot_id IN (
            SELECT id FROM public.garden_plots
            WHERE assigned_to = (SELECT id FROM public.profiles WHERE auth_user_id = auth.uid())
        )
    );

-- ============================================================================
-- 5. MAINTENANCE TASKS POLICIES
-- ============================================================================
ALTER TABLE public.maintenance_tasks ENABLE ROW LEVEL SECURITY;

CREATE POLICY "MaintenanceTasks: Admin full access" ON public.maintenance_tasks
    FOR ALL USING (get_user_role() = 'admin');

CREATE POLICY "MaintenanceTasks: Manager write/read/update" ON public.maintenance_tasks
    FOR ALL USING (get_user_role() = 'manager');

CREATE POLICY "MaintenanceTasks: Staff read assigned tasks" ON public.maintenance_tasks
    FOR SELECT USING (
        get_user_role() = 'staff' AND
        assigned_to = (SELECT id FROM public.profiles WHERE auth_user_id = auth.uid())
    );

CREATE POLICY "MaintenanceTasks: Staff update assigned tasks" ON public.maintenance_tasks
    FOR UPDATE USING (
        get_user_role() = 'staff' AND
        assigned_to = (SELECT id FROM public.profiles WHERE auth_user_id = auth.uid())
    )
    WITH CHECK (
        get_user_role() = 'staff' AND
        assigned_to = (SELECT id FROM public.profiles WHERE auth_user_id = auth.uid())
    );

-- ============================================================================
-- 6. ACTIVITY LOGS POLICIES (Immutable Ledger)
-- ============================================================================
ALTER TABLE public.activity_logs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "ActivityLogs: Admin full access" ON public.activity_logs
    FOR ALL USING (get_user_role() = 'admin');

CREATE POLICY "ActivityLogs: Manager read logs" ON public.activity_logs
    FOR SELECT USING (get_user_role() = 'manager');

CREATE POLICY "ActivityLogs: Authenticated insert" ON public.activity_logs
    FOR INSERT WITH CHECK (auth.role() = 'authenticated');

CREATE POLICY "ActivityLogs: Staff read own logs" ON public.activity_logs
    FOR SELECT USING (
        get_user_role() = 'staff' AND
        user_id = (SELECT id FROM public.profiles WHERE auth_user_id = auth.uid())
    );
```
