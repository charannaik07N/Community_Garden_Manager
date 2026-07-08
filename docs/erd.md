# Entity Relationship Diagram (ERD) & Domain Model
**Ticket:** ENG-139921  
**Epic:** Core Infrastructure Overhaul  
**Phase:** Capstone 1 Architecture Planning  
**Role:** Senior Staff Software Architect & Principal Full Stack Engineer  

---

## 1. Domain Model Overview

The Community Garden Manager domain is structured around a strict hierarchy of ownership and accountability. At the pinnacle is the authentication identity (`auth.users`), which maps 1-to-1 to an application profile (`profiles`). Profiles represent staff members, managers, and system administrators who interact with physical macro-structures (`garden_areas`), micro-cultivation beds (`garden_plots`), botanical yields (`plant_records`), and operational duties (`maintenance_tasks`). Every significant state change is recorded in an immutable ledger (`activity_logs`).

---

## 2. Mermaid.js Entity Relationship Diagram

The diagram below illustrates the complete database architecture, including exact cardinality, ownership boundaries, and foreign key relationships:

```mermaid
erDiagram
    AUTH_USERS ||--|| PROFILES : "has profile (1:1)"
    PROFILES ||--o{ GARDEN_AREAS : "creates (0:N)"
    PROFILES ||--o{ GARDEN_PLOTS : "assigned to (0:N)"
    PROFILES ||--o{ MAINTENANCE_TASKS : "responsible for (0:N)"
    PROFILES ||--o{ ACTIVITY_LOGS : "generates (0:N)"
    
    GARDEN_AREAS ||--o{ GARDEN_PLOTS : "contains (1:N)"
    GARDEN_PLOTS ||--o{ PLANT_RECORDS : "grows (1:N)"
    GARDEN_PLOTS ||--o{ MAINTENANCE_TASKS : "requires (1:N)"

    AUTH_USERS {
        uuid id PK
        string email
        jsonb raw_user_meta_data
        timestamptz created_at
    }

    PROFILES {
        uuid id PK
        uuid auth_user_id FK "UNIQUE -> auth.users"
        text full_name
        text email
        enum role "admin | manager | staff"
        timestamptz created_at
        timestamptz updated_at
    }

    GARDEN_AREAS {
        uuid id PK
        text name "UNIQUE"
        text description
        text location
        enum status "active | inactive | under_maintenance"
        uuid created_by FK "-> profiles.id (SET NULL)"
        timestamptz created_at
        timestamptz updated_at
    }

    GARDEN_PLOTS {
        uuid id PK
        uuid garden_area_id FK "-> garden_areas.id (CASCADE)"
        text plot_number
        numeric size
        text soil_type
        enum availability_status "available | assigned | fallow | maintenance"
        uuid assigned_to FK "-> profiles.id (SET NULL)"
        timestamptz created_at
        timestamptz updated_at
    }

    PLANT_RECORDS {
        uuid id PK
        uuid plot_id FK "-> garden_plots.id (CASCADE)"
        text plant_name
        text plant_type
        date planting_date
        enum health_status "thriving | healthy | needs_attention | diseased | dead"
        text notes
        timestamptz created_at
        timestamptz updated_at
    }

    MAINTENANCE_TASKS {
        uuid id PK
        uuid plot_id FK "-> garden_plots.id (CASCADE)"
        uuid assigned_to FK "-> profiles.id (SET NULL)"
        text title
        text description
        enum priority "low | medium | high | urgent"
        enum status "pending | in_progress | completed | cancelled"
        date due_date
        timestamptz created_at
        timestamptz updated_at
    }

    ACTIVITY_LOGS {
        uuid id PK
        uuid user_id FK "-> profiles.id (SET NULL)"
        text action
        text entity_type
        uuid entity_id
        jsonb metadata
        timestamptz created_at
    }
```

---

## 3. Relationship Cardinality & Ownership Analysis

| Parent Entity | Child Entity | Cardinality | Ownership & Delete Rule | Business Rule / Integrity Justification |
| :--- | :--- | :--- | :--- | :--- |
| `auth.users` | `profiles` | `1 : 1` | **Strict Ownership**<br>`ON DELETE CASCADE` | A profile cannot exist without an underlying Supabase authentication credential. Deleting the user account purges their profile. |
| `profiles` | `garden_areas` | `0 : N` | **Attribution Only**<br>`ON DELETE SET NULL` | Managers create garden areas. If a manager leaves the organization, the garden area remains operational; `created_by` becomes `NULL`. |
| `profiles` | `garden_plots` | `0 : N` | **Assignment Only**<br>`ON DELETE SET NULL` | Staff members are assigned plots. If staff leaves, plot history is preserved and `assigned_to` transitions to `NULL` for reassignment. |
| `profiles` | `maintenance_tasks`| `0 : N`| **Assignment Only**<br>`ON DELETE SET NULL` | Tasks assigned to departing staff remain in the system as unassigned/pending tasks so managers can re-route them. |
| `profiles` | `activity_logs` | `0 : N` | **Audit Attribution**<br>`ON DELETE SET NULL` | Audit records are immutable. If a user account is purged, the historical action record remains intact with `user_id = NULL`. |
| `garden_areas`| `garden_plots` | `1 : N` | **Strict Ownership**<br>`ON DELETE CASCADE` | A plot cannot physically exist without a parent garden area. Deleting or archiving an area cascades to all contained plots. |
| `garden_plots`| `plant_records` | `1 : N` | **Strict Ownership**<br>`ON DELETE CASCADE` | Plant histories are bound to specific physical beds. Deleting a plot removes its botanical logs. |
| `garden_plots`| `maintenance_tasks`| `1 : N`| **Strict Ownership**<br>`ON DELETE CASCADE` | Maintenance tasks (e.g., weeding, watering) apply directly to a plot. Removing the plot eliminates its pending tasks. |

---

## 4. Data Flow Architecture

The data flow model ensures that every user interaction follows a secure, validated path from the UI down to database persistence:

```mermaid
sequenceDiagram
    autonumber
    actor User as Garden Staff / Manager
    participant UI as Next.js 15 Client (React 19)
    participant Store as Zustand & SWR Cache
    participant API as Supabase PostgREST API
    participant DB as PostgreSQL Database Engine
    participant Auth as Supabase Auth & RLS

    User->>UI: Submit Form (e.g., Update Task Status)
    UI->>UI: Zod Client-Side Validation
    alt Validation Fails
        UI-->>User: Display Inline Error Messages
    else Validation Passes
        UI->>Store: Apply Optimistic UI Update (useOptimistic)
        UI->>API: PATCH /rest/v1/maintenance_tasks?id=eq.{id}
        API->>Auth: Verify JWT & Extract auth.uid()
        Auth->>DB: Execute Query inside RLS Context
        
        alt RLS Policy Denies Access
            DB-->>API: 42501 Permission Denied Error
            API-->>UI: Return Error Payload
            UI->>Store: Rollback Optimistic State
            UI-->>User: Display Toast Notification: Access Denied
        else RLS Policy Allows Access
            DB->>DB: Execute tr_maintenance_tasks_updated_at Trigger
            DB->>DB: Execute Audit Log Insertion
            DB-->>API: Return Updated Row Data
            API-->>UI: 200 OK (Success Envelope)
            UI->>Store: Revalidate Cache Snapshot
            UI-->>User: Confirm Task Completion
        end
    end
```
