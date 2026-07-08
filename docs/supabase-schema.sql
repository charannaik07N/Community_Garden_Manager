-- ============================================================================
-- Community Garden Manager — Production Supabase PostgreSQL Schema
-- Ticket: ENG-139921
-- Epic: Core Infrastructure Overhaul
-- Phase: Capstone 1 Architecture Planning
-- Role: Senior Staff Software Architect & Principal Full Stack Engineer
-- ============================================================================

-- Enable required PostgreSQL extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ============================================================================
-- 1. ENUM DEFINITIONS
-- ============================================================================
CREATE TYPE user_role AS ENUM ('admin', 'manager', 'staff');
CREATE TYPE area_status AS ENUM ('active', 'inactive', 'under_maintenance');
CREATE TYPE plot_status AS ENUM ('available', 'assigned', 'fallow', 'maintenance');
CREATE TYPE health_status AS ENUM ('thriving', 'healthy', 'needs_attention', 'diseased', 'dead');
CREATE TYPE task_priority AS ENUM ('low', 'medium', 'high', 'urgent');
CREATE TYPE task_status AS ENUM ('pending', 'in_progress', 'completed', 'cancelled');

-- ============================================================================
-- 2. TABLE DEFINITIONS
-- ============================================================================

-- ----------------------------------------------------------------------------
-- profiles: User profile information linked to Supabase GoTrue Auth
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    auth_user_id UUID NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,
    full_name TEXT NOT NULL CHECK (char_length(trim(full_name)) >= 2),
    email TEXT NOT NULL UNIQUE CHECK (email ~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'),
    role user_role NOT NULL DEFAULT 'staff',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- garden_areas: Macro-level sections within the community garden facility
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.garden_areas (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL UNIQUE CHECK (char_length(trim(name)) >= 3 AND char_length(name) <= 50),
    description TEXT,
    location TEXT,
    status area_status NOT NULL DEFAULT 'active',
    created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- garden_plots: Individual cultivable beds or plots within a garden area
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.garden_plots (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    garden_area_id UUID NOT NULL REFERENCES public.garden_areas(id) ON DELETE CASCADE,
    plot_number TEXT NOT NULL CHECK (char_length(trim(plot_number)) >= 1),
    size NUMERIC(8, 2) CHECK (size > 0),
    soil_type TEXT,
    availability_status plot_status NOT NULL DEFAULT 'available',
    assigned_to UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_area_plot_number UNIQUE (garden_area_id, plot_number)
);

-- ----------------------------------------------------------------------------
-- plant_records: Botanical history and crop tracking within garden plots
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.plant_records (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    plot_id UUID NOT NULL REFERENCES public.garden_plots(id) ON DELETE CASCADE,
    plant_name TEXT NOT NULL CHECK (char_length(trim(plant_name)) >= 2),
    plant_type TEXT,
    planting_date DATE NOT NULL DEFAULT CURRENT_DATE CHECK (planting_date <= CURRENT_DATE),
    health_status health_status NOT NULL DEFAULT 'healthy',
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- maintenance_tasks: Work items and maintenance duties assigned to staff
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.maintenance_tasks (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    plot_id UUID NOT NULL REFERENCES public.garden_plots(id) ON DELETE CASCADE,
    assigned_to UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    title TEXT NOT NULL CHECK (char_length(trim(title)) >= 3 AND char_length(title) <= 100),
    description TEXT,
    priority task_priority NOT NULL DEFAULT 'medium',
    status task_status NOT NULL DEFAULT 'pending',
    due_date DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- activity_logs: Immutable audit ledger capturing system and user actions
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.activity_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    action TEXT NOT NULL,
    entity_type TEXT NOT NULL,
    entity_id UUID,
    metadata JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================================
-- 3. INDEXING STRATEGY (Performance & FK Join Optimization)
-- ============================================================================

-- Foreign Key Indexes (Essential for preventing sequential scans on joins)
CREATE INDEX IF NOT EXISTS idx_profiles_auth_user_id ON public.profiles(auth_user_id);
CREATE INDEX IF NOT EXISTS idx_garden_areas_created_by ON public.garden_areas(created_by);
CREATE INDEX IF NOT EXISTS idx_garden_plots_area_id ON public.garden_plots(garden_area_id);
CREATE INDEX IF NOT EXISTS idx_garden_plots_assigned_to ON public.garden_plots(assigned_to);
CREATE INDEX IF NOT EXISTS idx_plant_records_plot_id ON public.plant_records(plot_id);
CREATE INDEX IF NOT EXISTS idx_maintenance_tasks_plot_id ON public.maintenance_tasks(plot_id);
CREATE INDEX IF NOT EXISTS idx_maintenance_tasks_assigned_to ON public.maintenance_tasks(assigned_to);
CREATE INDEX IF NOT EXISTS idx_activity_logs_user_id ON public.activity_logs(user_id);
CREATE INDEX IF NOT EXISTS idx_activity_logs_entity ON public.activity_logs(entity_type, entity_id);

-- Composite & Partial Indexes for Common Dashboard Queries
CREATE INDEX IF NOT EXISTS idx_plots_area_status ON public.garden_plots(garden_area_id, availability_status);
CREATE INDEX IF NOT EXISTS idx_tasks_pending_due ON public.maintenance_tasks(assigned_to, due_date)
    WHERE status != 'completed' AND status != 'cancelled';
CREATE INDEX IF NOT EXISTS idx_activity_logs_created_at_desc ON public.activity_logs(created_at DESC);

-- ============================================================================
-- 4. AUTOMATED TRIGGERS & HELPER FUNCTIONS
-- ============================================================================

-- Function: Automatically update updated_at timestamp on row modification
CREATE OR REPLACE FUNCTION public.fn_update_timestamp()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Bind updated_at trigger to all operational tables
CREATE TRIGGER tr_profiles_updated_at
    BEFORE UPDATE ON public.profiles
    FOR EACH ROW EXECUTE FUNCTION public.fn_update_timestamp();

CREATE TRIGGER tr_garden_areas_updated_at
    BEFORE UPDATE ON public.garden_areas
    FOR EACH ROW EXECUTE FUNCTION public.fn_update_timestamp();

CREATE TRIGGER tr_garden_plots_updated_at
    BEFORE UPDATE ON public.garden_plots
    FOR EACH ROW EXECUTE FUNCTION public.fn_update_timestamp();

CREATE TRIGGER tr_plant_records_updated_at
    BEFORE UPDATE ON public.plant_records
    FOR EACH ROW EXECUTE FUNCTION public.fn_update_timestamp();

CREATE TRIGGER tr_maintenance_tasks_updated_at
    BEFORE UPDATE ON public.maintenance_tasks
    FOR EACH ROW EXECUTE FUNCTION public.fn_update_timestamp();

-- Function: Automatically create profile when a new user signs up via Supabase Auth
CREATE OR REPLACE FUNCTION public.fn_handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO public.profiles (auth_user_id, full_name, email, role)
    VALUES (
        NEW.id,
        COALESCE(NEW.raw_user_meta_data->>'full_name', 'New Gardener'),
        NEW.email,
        COALESCE((NEW.raw_user_meta_data->>'role')::user_role, 'staff'::user_role)
    );
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Trigger on auth.users
CREATE OR REPLACE TRIGGER tr_on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.fn_handle_new_user();

-- ============================================================================
-- 5. ROW LEVEL SECURITY (RLS) ARCHITECTURE & POLICIES
-- ============================================================================

-- Enable RLS on every table (Zero-Trust Security)
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.garden_areas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.garden_plots ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.plant_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.maintenance_tasks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.activity_logs ENABLE ROW LEVEL SECURITY;

-- Helper Function: Check if current authenticated user has a specific role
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

-- ----------------------------------------------------------------------------
-- Profiles Policies
-- ----------------------------------------------------------------------------
CREATE POLICY "Profiles: Admin full access" ON public.profiles
    FOR ALL USING (get_user_role() = 'admin');

CREATE POLICY "Profiles: Everyone can read profiles" ON public.profiles
    FOR SELECT USING (auth.role() = 'authenticated');

CREATE POLICY "Profiles: Users can update own profile" ON public.profiles
    FOR UPDATE USING (auth_user_id = auth.uid());

-- ----------------------------------------------------------------------------
-- Garden Areas Policies
-- ----------------------------------------------------------------------------
CREATE POLICY "GardenAreas: Admin full access" ON public.garden_areas
    FOR ALL USING (get_user_role() = 'admin');

CREATE POLICY "GardenAreas: Manager create/read/update" ON public.garden_areas
    FOR ALL USING (get_user_role() = 'manager');

CREATE POLICY "GardenAreas: Staff read assigned areas" ON public.garden_areas
    FOR SELECT USING (
        get_user_role() = 'staff' AND
        id IN (
            SELECT garden_area_id FROM public.garden_plots
            WHERE assigned_to = (SELECT id FROM public.profiles WHERE auth_user_id = auth.uid())
        )
    );

-- ----------------------------------------------------------------------------
-- Garden Plots Policies
-- ----------------------------------------------------------------------------
CREATE POLICY "GardenPlots: Admin full access" ON public.garden_plots
    FOR ALL USING (get_user_role() = 'admin');

CREATE POLICY "GardenPlots: Manager create/read/update" ON public.garden_plots
    FOR ALL USING (get_user_role() = 'manager');

CREATE POLICY "GardenPlots: Staff read assigned plots" ON public.garden_plots
    FOR SELECT USING (
        get_user_role() = 'staff' AND
        assigned_to = (SELECT id FROM public.profiles WHERE auth_user_id = auth.uid())
    );

-- ----------------------------------------------------------------------------
-- Plant Records Policies
-- ----------------------------------------------------------------------------
CREATE POLICY "PlantRecords: Admin full access" ON public.plant_records
    FOR ALL USING (get_user_role() = 'admin');

CREATE POLICY "PlantRecords: Manager create/read/update" ON public.plant_records
    FOR ALL USING (get_user_role() = 'manager');

CREATE POLICY "PlantRecords: Staff read plants in assigned plots" ON public.plant_records
    FOR SELECT USING (
        get_user_role() = 'staff' AND
        plot_id IN (
            SELECT id FROM public.garden_plots
            WHERE assigned_to = (SELECT id FROM public.profiles WHERE auth_user_id = auth.uid())
        )
    );

-- ----------------------------------------------------------------------------
-- Maintenance Tasks Policies
-- ----------------------------------------------------------------------------
CREATE POLICY "MaintenanceTasks: Admin full access" ON public.maintenance_tasks
    FOR ALL USING (get_user_role() = 'admin');

CREATE POLICY "MaintenanceTasks: Manager create/read/update" ON public.maintenance_tasks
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

-- ----------------------------------------------------------------------------
-- Activity Logs Policies
-- ----------------------------------------------------------------------------
CREATE POLICY "ActivityLogs: Admin full access" ON public.activity_logs
    FOR ALL USING (get_user_role() = 'admin');

CREATE POLICY "ActivityLogs: Manager read logs" ON public.activity_logs
    FOR SELECT USING (get_user_role() = 'manager');

CREATE POLICY "ActivityLogs: Authenticated users can insert logs" ON public.activity_logs
    FOR INSERT WITH CHECK (auth.role() = 'authenticated');

CREATE POLICY "ActivityLogs: Staff read own logs" ON public.activity_logs
    FOR SELECT USING (
        get_user_role() = 'staff' AND
        user_id = (SELECT id FROM public.profiles WHERE auth_user_id = auth.uid())
    );
