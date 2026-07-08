# Supabase Client SDK API Contracts & State Management
**Ticket:** ENG-139921  
**Epic:** Core Infrastructure Overhaul  
**Phase:** Capstone 1 Architecture Planning  
**Role:** Senior Staff Software Architect & Principal Full Stack Engineer  

---

## 1. Architectural Standard: Serverless PostgREST API

In alignment with modern cloud-native enterprise architecture, the Community Garden Manager **does not utilize Express.js, NestJS, or custom Node.js middleware servers**. Instead, all data operations execute directly between the Next.js 15 frontend (via Server Components, Server Actions, or Client Components) and the Supabase PostgREST API using the official `@supabase/supabase-js` client SDK.

### The Universal Response Envelope
To guarantee UI stability and eliminate unhandled runtime exceptions, all Supabase SDK calls are wrapped in a standardized TypeScript response envelope. Every query contract MUST explicitly account for six operational states:
1. **Loading State:** Initial or fetching state during async execution.
2. **Success State:** Query executed successfully and returned populated data.
3. **Empty State:** Query executed successfully but returned zero records (must never show a blank screen).
4. **Error State:** Network failure, database timeout, or PostgREST execution error.
5. **Validation Failure State:** Zod runtime validation rejected the payload before API transmission.
6. **Permission Denied State:** Supabase Row Level Security (RLS) blocked the operation (HTTP 403 / Postgres code `42501`).

```typescript
// Standardized Universal API Contract Envelope
export type ApiState<T> = 
  | { status: 'loading' }
  | { status: 'success'; data: T; message?: string }
  | { status: 'empty'; data: []; message: string }
  | { status: 'error'; error: string; code?: string }
  | { status: 'validation_error'; fields: Array<{ field: string; error: string }> }
  | { status: 'permission_denied'; error: string; code: '42501' };
```

---

## 2. Entity API Contracts

### 2.1 Garden Areas Contract
#### Action: Create Garden Area
```typescript
const { data, error } = await supabase
  .from('garden_areas')
  .insert([
    {
      name: 'Northside Community Orchard',
      description: 'Raised beds and fruit trees for senior citizens.',
      location: 'Section 4, Near North Gate',
      status: 'active',
      created_by: user.id
    }
  ])
  .select()
  .single();
```

#### Response Payloads by State
- **Success State:**
  ```json
  {
    "success": true,
    "data": {
      "id": "550e8400-e29b-41d4-a716-446655440001",
      "name": "Northside Community Orchard",
      "description": "Raised beds and fruit trees for senior citizens.",
      "location": "Section 4, Near North Gate",
      "status": "active",
      "created_by": "a0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11",
      "created_at": "2026-07-08T07:15:00.000Z",
      "updated_at": "2026-07-08T07:15:00.000Z"
    }
  }
  ```
- **Empty State (When querying gardens list):**
  ```json
  {
    "success": true,
    "data": [],
    "message": "No garden records found. Click 'Create Garden Area' to get started."
  }
  ```
- **Error State:**
  ```json
  {
    "success": false,
    "error": "Database connection timeout. Please check your internet connection.",
    "code": "57P01"
  }
  ```
- **Validation Failure State (Zod interception):**
  ```json
  {
    "success": false,
    "status": "validation_error",
    "fields": [
      {
        "field": "name",
        "error": "Garden name must be at least 3 characters and cannot contain HTML tags."
      }
    ]
  }
  ```
- **Permission Denied State (Staff attempting creation):**
  ```json
  {
    "success": false,
    "error": "Permission Denied: Only Managers and Admins can create new garden areas.",
    "code": "42501"
  }
  ```

---

### 2.2 Garden Plots Contract
#### Action: Query Assigned Plots with Relational Joins
```typescript
const { data, error } = await supabase
  .from('garden_plots')
  .select(`
    *,
    garden_areas (name, location),
    profiles:assigned_to (full_name, email)
  `)
  .eq('assigned_to', authUserId)
  .order('plot_number', { ascending: true });
```

#### Response Payloads by State
- **Success State:**
  ```json
  {
    "success": true,
    "data": [
      {
        "id": "660e8400-e29b-41d4-a716-446655440002",
        "garden_area_id": "550e8400-e29b-41d4-a716-446655440001",
        "plot_number": "A-12",
        "size": 12.50,
        "soil_type": "Loamy Compost",
        "availability_status": "assigned",
        "assigned_to": "a0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11",
        "created_at": "2026-07-08T07:15:00.000Z",
        "updated_at": "2026-07-08T07:15:00.000Z",
        "garden_areas": {
          "name": "Northside Community Orchard",
          "location": "Section 4, Near North Gate"
        },
        "profiles": {
          "full_name": "Marcus Vance",
          "email": "m.vance@garden.org"
        }
      }
    ]
  }
  ```
- **Empty State:**
  ```json
  {
    "success": true,
    "data": [],
    "message": "You currently have no garden plots assigned to your profile."
  }
  ```
- **Permission Denied State (Staff viewing another user's unassigned plot):**
  ```json
  {
    "success": false,
    "error": "Permission Denied: You do not have authorization to view this plot.",
    "code": "42501"
  }
  ```

---

### 2.3 Plant Records Contract
#### Action: Add Botanical Record to Plot
```typescript
const { data, error } = await supabase
  .from('plant_records')
  .insert([
    {
      plot_id: '660e8400-e29b-41d4-a716-446655440002',
      plant_name: 'Heirloom Brandywine Tomato',
      plant_type: 'Vegetable',
      planting_date: '2026-05-15',
      health_status: 'thriving',
      notes: 'Applied organic compost. Blossoms appearing strong.'
    }
  ])
  .select()
  .single();
```

#### Response Payloads by State
- **Success State:**
  ```json
  {
    "success": true,
    "data": {
      "id": "770e8400-e29b-41d4-a716-446655440003",
      "plot_id": "660e8400-e29b-41d4-a716-446655440002",
      "plant_name": "Heirloom Brandywine Tomato",
      "plant_type": "Vegetable",
      "planting_date": "2026-05-15",
      "health_status": "thriving",
      "notes": "Applied organic compost. Blossoms appearing strong.",
      "created_at": "2026-07-08T07:16:00.000Z",
      "updated_at": "2026-07-08T07:16:00.000Z"
    }
  }
  ```
- **Validation Failure State:**
  ```json
  {
    "success": false,
    "status": "validation_error",
    "fields": [
      {
        "field": "planting_date",
        "error": "Planting date cannot be in the future."
      }
    ]
  }
  ```

---

### 2.4 Maintenance Tasks Contract
#### Action: Update Task Status & Priority (Staff Action)
```typescript
const { data, error } = await supabase
  .from('maintenance_tasks')
  .update({
    status: 'completed',
    updated_at: new Date().toISOString()
  })
  .eq('id', taskId)
  .eq('assigned_to', authUserId) // Additional client-side guard
  .select()
  .single();
```

#### Response Payloads by State
- **Success State:**
  ```json
  {
    "success": true,
    "data": {
      "id": "880e8400-e29b-41d4-a716-446655440004",
      "plot_id": "660e8400-e29b-41d4-a716-446655440002",
      "assigned_to": "a0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11",
      "title": "Prune lower foliage and stake tomato vines",
      "description": "Prevent soil-borne fungus by removing lowest 6 inches of leaves.",
      "priority": "high",
      "status": "completed",
      "due_date": "2026-07-10",
      "created_at": "2026-07-01T08:00:00.000Z",
      "updated_at": "2026-07-08T07:17:00.000Z"
    }
  }
  ```
- **Empty State (No pending tasks):**
  ```json
  {
    "success": true,
    "data": [],
    "message": "You're all caught up! No pending maintenance tasks assigned."
  }
  ```
- **Permission Denied State (Staff attempting to modify another user's task):**
  ```json
  {
    "success": false,
    "error": "Permission Denied: You can only update maintenance tasks assigned directly to your profile.",
    "code": "42501"
  }
  ```

---

### 2.5 Profiles Contract
#### Action: Query Staff Profiles for Task Assignment (Manager Action)
```typescript
const { data, error } = await supabase
  .from('profiles')
  .select('id, full_name, email, role')
  .in('role', ['manager', 'staff'])
  .order('full_name', { ascending: true });
```

#### Response Payloads by State
- **Success State:**
  ```json
  {
    "success": true,
    "data": [
      {
        "id": "a0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11",
        "full_name": "Marcus Vance",
        "email": "m.vance@garden.org",
        "role": "staff"
      },
      {
        "id": "b1ffcd00-1d2e-4fa9-cc7e-7cc0ce491b22",
        "full_name": "Sarah Jenkins",
        "email": "s.jenkins@garden.org",
        "role": "manager"
      }
    ]
  }
  ```
- **Permission Denied State (Staff attempting to list all profiles):**
  ```json
  {
    "success": false,
    "error": "Permission Denied: Staff members cannot enumerate system profiles.",
    "code": "42501"
  }
  ```

---

### 2.6 Activity Logs Contract
#### Action: Query Audit Trail with Pagination (Manager/Admin Action)
```typescript
const { data, error, count } = await supabase
  .from('activity_logs')
  .select('*, profiles(full_name, role)', { count: 'exact' })
  .order('created_at', { ascending: false })
  .range(0, 19); // 20 items per page
```

#### Response Payloads by State
- **Success State:**
  ```json
  {
    "success": true,
    "data": [
      {
        "id": "990e8400-e29b-41d4-a716-446655440005",
        "user_id": "a0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11",
        "action": "UPDATE_TASK_STATUS",
        "entity_type": "maintenance_tasks",
        "entity_id": "880e8400-e29b-41d4-a716-446655440004",
        "metadata": { "old_status": "in_progress", "new_status": "completed" },
        "created_at": "2026-07-08T07:17:00.000Z",
        "profiles": {
          "full_name": "Marcus Vance",
          "role": "staff"
        }
      }
    ],
    "total_count": 142
  }
  ```
- **Empty State:**
  ```json
  {
    "success": true,
    "data": [],
    "message": "No activity logs recorded for this timeframe."
  }
  ```

---

## 3. Realtime Subscriptions Contract

To enable live collaboration without page refreshes, the client subscribes to Postgres WebSocket mutations:

```typescript
// Realtime Contract: Listen for Task updates on assigned plots
const subscription = supabase
  .channel('public:maintenance_tasks')
  .on(
    'postgres_changes',
    {
      event: 'UPDATE',
      schema: 'public',
      table: 'maintenance_tasks',
      filter: `assigned_to=eq.${authUserId}`
    },
    (payload) => {
      console.log('[Realtime] Task Modified:', payload.new);
      useTaskStore.getState().updateTaskInCache(payload.new);
    }
  )
  .subscribe();
```
