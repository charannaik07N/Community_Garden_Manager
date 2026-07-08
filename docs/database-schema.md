# Supabase PostgreSQL Database Schema & Data Dictionary
**Ticket:** ENG-139921  
**Epic:** Core Infrastructure Overhaul  
**Phase:** Capstone 1 Architecture Planning  
**Role:** Senior Staff Software Architect & Principal Full Stack Engineer  

---

## 1. Relational Normalization & Design Philosophy

The database architecture adheres strictly to **Third Normal Form (3NF)** to eliminate redundancy, prevent data anomalies, and guarantee data integrity across all garden management operations.
- **Atomic Values:** All attributes contain indivisible values. Multi-valued fields (such as comma-separated plant histories or task lists) are strictly prohibited and modeled as dedicated child tables (`plant_records`, `maintenance_tasks`).
- **Functional Dependency:** Every non-key attribute is functionally dependent entirely on the primary key. For example, plot soil types and sizes live in `garden_plots`, while plant health status lives in `plant_records`.
- **Surrogate Keys:** All entities utilize universally unique identifiers (`UUIDv4`) generated natively by PostgreSQL via `gen_random_uuid()`. This prevents sequential guessing attacks, enables distributed offline ID generation on clients, and avoids hot-spotting in B-Tree indexes.
- **Audit Timestamps:** Every operational entity includes `created_at` and `updated_at` timestamps. The `updated_at` column is maintained automatically via a PostgreSQL database trigger before any row update.

---

## 2. PostgreSQL Enum Definitions

To enforce domain integrity and prevent invalid string inserts at the kernel level, custom PostgreSQL `ENUM` types are defined:

```sql
CREATE TYPE user_role AS ENUM ('admin', 'manager', 'staff');
CREATE TYPE area_status AS ENUM ('active', 'inactive', 'under_maintenance');
CREATE TYPE plot_status AS ENUM ('available', 'assigned', 'fallow', 'maintenance');
CREATE TYPE health_status AS ENUM ('thriving', 'healthy', 'needs_attention', 'diseased', 'dead');
CREATE TYPE task_priority AS ENUM ('low', 'medium', 'high', 'urgent');
CREATE TYPE task_status AS ENUM ('pending', 'in_progress', 'completed', 'cancelled');
```

---

## 3. Entity Data Dictionary

### 3.1 `profiles`
Stores user profile information linked 1-to-1 with Supabase GoTrue authentication (`auth.users`).

| Column Name | Data Type | Nullable | Default | Constraints / FK | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `id` | `UUID` | No | `gen_random_uuid()` | `PRIMARY KEY` | Unique surrogate key for the profile. |
| `auth_user_id` | `UUID` | No | — | `UNIQUE`, FK to `auth.users(id)` | Link to Supabase Auth system. ON DELETE CASCADE. |
| `full_name` | `TEXT` | No | — | `length(full_name) >= 2` | User's full display name. |
| `email` | `TEXT` | No | — | `UNIQUE`, Valid email format | User's email address (mirrored from Auth). |
| `role` | `user_role` | No | `'staff'` | `user_role` enum | Authorization role (`admin`, `manager`, `staff`). |
| `created_at` | `TIMESTAMPTZ` | No | `now()` | — | Timestamp when profile was created. |
| `updated_at` | `TIMESTAMPTZ` | No | `now()` | — | Timestamp when profile was last modified. |

---

### 3.2 `garden_areas`
Represents physical macro-areas or sections within the community garden facility.

| Column Name | Data Type | Nullable | Default | Constraints / FK | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `id` | `UUID` | No | `gen_random_uuid()` | `PRIMARY KEY` | Unique identifier for the garden area. |
| `name` | `TEXT` | No | — | `UNIQUE`, `length >= 3` | Descriptive name of the garden area. |
| `description` | `TEXT` | Yes | `NULL` | — | Detailed notes about the area's purpose or layout. |
| `location` | `TEXT` | Yes | `NULL` | — | Physical GPS coordinates or site landmarks. |
| `status` | `area_status`| No | `'active'` | `area_status` enum | Operational status of the area. |
| `created_by` | `UUID` | Yes | `NULL` | FK to `profiles(id)` | Manager/Admin who created the record. ON DELETE SET NULL. |
| `created_at` | `TIMESTAMPTZ` | No | `now()` | — | Timestamp of creation. |
| `updated_at` | `TIMESTAMPTZ` | No | `now()` | — | Timestamp of last modification. |

---

### 3.3 `garden_plots`
Represents individual cultivable plots or raised beds within a garden area.

| Column Name | Data Type | Nullable | Default | Constraints / FK | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `id` | `UUID` | No | `gen_random_uuid()` | `PRIMARY KEY` | Unique identifier for the plot. |
| `garden_area_id`| `UUID` | No | — | FK to `garden_areas(id)` | Parent garden area. ON DELETE CASCADE. |
| `plot_number` | `TEXT` | No | — | `UNIQUE(garden_area_id, plot_number)` | Alphanumeric identifier (e.g., "A-12", "Bed-4"). |
| `size` | `NUMERIC(8,2)`| Yes | `NULL` | `size > 0` | Surface area in square meters. |
| `soil_type` | `TEXT` | Yes | `NULL` | — | Description of soil (e.g., "Loamy", "Clay", "Compost-rich"). |
| `availability_status`| `plot_status`| No | `'available'`| `plot_status` enum | Current occupancy and availability status. |
| `assigned_to` | `UUID` | Yes | `NULL` | FK to `profiles(id)` | Staff member or gardener assigned to maintain the plot. |
| `created_at` | `TIMESTAMPTZ` | No | `now()` | — | Timestamp of creation. |
| `updated_at` | `TIMESTAMPTZ` | No | `now()` | — | Timestamp of last modification. |

---

### 3.4 `plant_records`
Tracks individual crops, plants, or botanical species growing within a specific plot.

| Column Name | Data Type | Nullable | Default | Constraints / FK | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `id` | `UUID` | No | `gen_random_uuid()` | `PRIMARY KEY` | Unique identifier for the plant record. |
| `plot_id` | `UUID` | No | — | FK to `garden_plots(id)` | Parent plot where the plant is growing. ON DELETE CASCADE. |
| `plant_name` | `TEXT` | No | — | `length >= 2` | Common or scientific name (e.g., "Heirloom Tomato"). |
| `plant_type` | `TEXT` | Yes | `NULL` | — | Botanical category (e.g., "Vegetable", "Herb", "Perennial"). |
| `planting_date` | `DATE` | No | `CURRENT_DATE`| `planting_date <= CURRENT_DATE`| Date when seeds or seedlings were planted. |
| `health_status` | `health_status`| No | `'healthy'` | `health_status` enum | Evaluated health condition of the plant. |
| `notes` | `TEXT` | Yes | `NULL` | — | Observation notes, watering schedules, or fertilizer logs. |
| `created_at` | `TIMESTAMPTZ` | No | `now()` | — | Timestamp of record creation. |
| `updated_at` | `TIMESTAMPTZ` | No | `now()` | — | Timestamp of last modification. |

---

### 3.5 `maintenance_tasks`
Operational work items and maintenance duties assigned to staff for specific plots.

| Column Name | Data Type | Nullable | Default | Constraints / FK | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `id` | `UUID` | No | `gen_random_uuid()` | `PRIMARY KEY` | Unique identifier for the maintenance task. |
| `plot_id` | `UUID` | No | — | FK to `garden_plots(id)` | Associated garden plot. ON DELETE CASCADE. |
| `assigned_to` | `UUID` | Yes | `NULL` | FK to `profiles(id)` | Staff member responsible for task execution. |
| `title` | `TEXT` | No | — | `length >= 3` | Concise summary of the task (e.g., "Prune tomato suckers"). |
| `description` | `TEXT` | Yes | `NULL` | — | Detailed instructions or required equipment. |
| `priority` | `task_priority`| No | `'medium'` | `task_priority` enum | Urgency level (`low`, `medium`, `high`, `urgent`). |
| `status` | `task_status` | No | `'pending'` | `task_status` enum | Execution state (`pending`, `in_progress`, `completed`). |
| `due_date` | `DATE` | Yes | `NULL` | — | Target completion date. |
| `created_at` | `TIMESTAMPTZ` | No | `now()` | — | Timestamp of task creation. |
| `updated_at` | `TIMESTAMPTZ` | No | `now()` | — | Timestamp of last modification. |

---

### 3.6 `activity_logs`
Immutable append-only audit trail capturing all critical system events and user actions.

| Column Name | Data Type | Nullable | Default | Constraints / FK | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `id` | `UUID` | No | `gen_random_uuid()` | `PRIMARY KEY` | Unique identifier for the audit log entry. |
| `user_id` | `UUID` | Yes | `NULL` | FK to `profiles(id)` | Actor who triggered the event. ON DELETE SET NULL. |
| `action` | `TEXT` | No | — | e.g., `'CREATE'`, `'UPDATE'` | Action performed on the target entity. |
| `entity_type` | `TEXT` | No | — | e.g., `'garden_plots'` | Table or domain entity being modified. |
| `entity_id` | `UUID` | Yes | `NULL` | — | UUID of the specific target row modified. |
| `metadata` | `JSONB` | Yes | `'{}'::jsonb`| Valid JSONB object | Snapshot of changed fields or IP/device metadata. |
| `created_at` | `TIMESTAMPTZ` | No | `now()` | — | Immutable timestamp when the event occurred. |

---

## 4. Foreign Keys & Cascade Rules

To prevent orphan records and maintain database integrity during deletions, strict cascade rules are applied:

```mermaid
graph LR
    A[auth.users] -->|ON DELETE CASCADE| B[profiles]
    B -->|ON DELETE SET NULL| C[garden_areas : created_by]
    B -->|ON DELETE SET NULL| D[garden_plots : assigned_to]
    B -->|ON DELETE SET NULL| E[maintenance_tasks : assigned_to]
    B -->|ON DELETE SET NULL| F[activity_logs : user_id]
    
    C -->|ON DELETE CASCADE| D[garden_plots]
    D -->|ON DELETE CASCADE| G[plant_records]
    D -->|ON DELETE CASCADE| E[maintenance_tasks]
```

1. **`profiles.auth_user_id` -> `auth.users(id)` (`ON DELETE CASCADE`):** When a user account is deleted in Supabase Auth, their application profile is automatically wiped.
2. **`garden_plots.garden_area_id` -> `garden_areas(id)` (`ON DELETE CASCADE`):** Deleting an entire garden area (e.g., closing a facility) automatically removes all contained plots, plants, and pending tasks.
3. **`plant_records.plot_id` & `maintenance_tasks.plot_id` -> `garden_plots(id)` (`ON DELETE CASCADE`):** Deleting a plot removes its botanical history and pending maintenance work.
4. **`assigned_to` & `created_by` & `user_id` -> `profiles(id)` (`ON DELETE SET NULL`):** If a staff member or manager leaves the organization and their profile is removed, historical garden areas, plots, tasks, and audit logs **must not be deleted**. The foreign key reference is set to `NULL`, preserving operational history while removing personal attribution.

---

## 5. Indexing Strategy

To guarantee sub-10ms query performance even with large datasets, strategic B-Tree and partial indexes are defined:

### 5.1 Foreign Key Indexing (Preventing Table Scans on Joins)
PostgreSQL does not automatically index foreign keys. We explicitly index every FK:
- `CREATE INDEX idx_profiles_auth_user_id ON profiles(auth_user_id);`
- `CREATE INDEX idx_garden_areas_created_by ON garden_areas(created_by);`
- `CREATE INDEX idx_garden_plots_area_id ON garden_plots(garden_area_id);`
- `CREATE INDEX idx_garden_plots_assigned_to ON garden_plots(assigned_to);`
- `CREATE INDEX idx_plant_records_plot_id ON plant_records(plot_id);`
- `CREATE INDEX idx_maintenance_tasks_plot_id ON maintenance_tasks(plot_id);`
- `CREATE INDEX idx_maintenance_tasks_assigned_to ON maintenance_tasks(assigned_to);`
- `CREATE INDEX idx_activity_logs_user_id ON activity_logs(user_id);`
- `CREATE INDEX idx_activity_logs_entity ON activity_logs(entity_type, entity_id);`

### 5.2 Composite & Partial Indexing (Optimizing Workflows)
- **Active Task Queue:** Staff dashboards query pending tasks sorted by due date. A partial index ensures high efficiency without indexing completed historical tasks:
  ```sql
  CREATE INDEX idx_tasks_pending_due ON maintenance_tasks(assigned_to, due_date)
  WHERE status != 'completed' AND status != 'cancelled';
  ```
- **Plot Availability Lookup:** Managers frequently filter plots by area and status:
  ```sql
  CREATE INDEX idx_plots_area_status ON garden_plots(garden_area_id, availability_status);
  ```
- **Audit Trail Pagination:** Sorting logs chronologically for compliance review:
  ```sql
  CREATE INDEX idx_activity_logs_created_at_desc ON activity_logs(created_at DESC);
  ```

---

## 6. Data Retention & Archival Strategy

As the community garden operates over multiple growing seasons, the `activity_logs`, `plant_records`, and completed `maintenance_tasks` tables will grow significantly. To maintain peak performance:
1. **Audit Log Partitioning / Archival:**
   - `activity_logs` is treated as an immutable append-only ledger.
   - After **12 months**, historical audit records are exported to cold Supabase Storage (Parquet/JSONB format) and purged from the hot transactional table via a scheduled PostgreSQL cron job (`pg_cron`).
2. **Seasonal Plant Archival:**
   - Dead or harvested plant records older than **2 growing seasons (24 months)** are transitioned to an archive schema (`archive.plant_records`) to keep active plot queries lean while preserving botanical yields and soil rotation history for agricultural analysis.
3. **Soft vs. Hard Deletion:**
   - Active operational entities (`garden_areas`, `garden_plots`) utilize hard deletion with cascade rules when explicitly deleted by an Admin.
   - For routine end-of-season plot resets, managers transition `plot_status` to `'fallow'` or `'maintenance'` rather than deleting the plot record.
