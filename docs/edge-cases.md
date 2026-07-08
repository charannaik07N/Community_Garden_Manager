# Edge Case Handling, Resiliency & Offline Architecture
**Ticket:** ENG-139921  
**Epic:** Core Infrastructure Overhaul  
**Phase:** Capstone 1 Architecture Planning  
**Role:** Senior Staff Software Architect & Principal Full Stack Engineer  

---

## 1. Empty Data State Architecture

A common failure mode in enterprise dashboards is rendering blank screens or empty divs when database queries return zero records. This leaves users confused about whether the system is broken, loading, or genuinely empty.

### 1.1 The "Never Blank" Rule & Component Contract
We mandate that **no page, table, or list may ever render a blank screen**. Whenever a Supabase SDK query returns an empty array (`data: []`), the UI must immediately substitute an **Empty State Primitive** adhering to a standardized four-part structure:
1. **Visual Anchor:** An accessible, high-contrast monochrome Lucide icon (e.g., `Sprout`, `ClipboardList`, `MapPin`) rendered inside a muted circular container.
2. **Clear Title:** Concise, non-technical explanation of the current state.
3. **Descriptive Context:** Guidance explaining *why* the view is empty and what steps will populate it.
4. **Call to Action (CTA):** An action button (if authorized by RLS/RBAC) directing the user to create the missing entity.

---

### 1.2 Concrete Empty State Implementations

#### Case A: Garden Areas Dashboard (Empty Facility)
- **Condition:** An Admin or Manager opens the main dashboard before any garden areas have been created.
- **Title:** `"No garden data found"`
- **Message:** `"The community garden facility currently has no active garden areas configured. Create your first macro-area to begin plotting beds and assigning staff."`
- **CTA Button:** `"+ Create Garden Area"` (Visible to Admin/Manager only).

#### Case B: Staff Task List (All Caught Up)
- **Condition:** A field staff member views their assigned maintenance duties, but all tasks are marked completed or none have been assigned.
- **Title:** `"No assigned tasks available"`
- **Message:** `"You're all caught up! There are no pending maintenance or cultivation tasks assigned to your plots at this time."`
- **CTA Button:** `"View My Assigned Plots"` or `"Review Completed Tasks"`.

---

## 2. Bad Internet & Offline Resiliency Strategy

Community gardens are outdoor agricultural facilities. Field staff frequently work in rural areas, large plots, or greenhouses where cellular reception fluctuates between throttled 3G, spotty EDGE, and complete dead zones.

```mermaid
stateDiagram-v2
    [*] --> Online: Network Stable
    Online --> Throttled: Cellular Degradation (400ms RTT)
    Throttled --> Offline: Connection Lost
    
    state Throttled {
        [*] --> RenderSkeleton: Fetch Triggered
        RenderSkeleton --> CheckTimeout: Wait <= 10s
        CheckTimeout --> Success: Response Received
        CheckTimeout --> GracefulDegradation: Timeout Exceeded (10s)
    }
    
    state Offline {
        [*] --> RenderCached: Load Zustand / SWR Cache
        RenderCached --> DisplayOfflineBanner: Show Informational Badge
        DisplayOfflineBanner --> QueueMutations: Store Write Requests Locally
    }
    
    Offline --> Online: Connectivity Restored
    Online --> ReplayQueue: Background Replay of Queued Mutations
```

### 2.1 Loading Skeletons (Zero Cumulative Layout Shift)
When data fetching is throttled by slow cellular networks, replacing content with spinning loaders causes severe layout shift (CLS) once data hydrates.
- We implement **Shimmer Skeletons** (`<Skeleton />` from Shadcn UI) that mirror the exact pixel dimensions of garden plot cards, data tables, and form inputs.
- The UI remains structurally stable, maintaining a **CLS < 0.05**.

### 2.2 Timeout Handling & Graceful Degradation
Default browser fetch implementations can hang indefinitely on dropped mobile connections.
- All Supabase SDK queries are wrapped with an explicit **10-second timeout abort controller**.
- If a query fails to respond within 10 seconds, the request terminates cleanly, preventing UI freezing and transitioning to the offline cache fallback.

### 2.3 Cached Data Fallback & Offline Banner
- **Zustand / SWR Cache Persistence:** When a network drop occurs during a query, the application immediately falls back to the most recent in-memory cache snapshot.
- **Non-Intrusive Offline Banner:** A sleek, monochrome alert banner slides into the top of the viewport:  
  `"[Offline Mode] Cellular connection lost. Displaying cached garden records from 10 minutes ago. Any changes you make will be saved locally and synced when connection is restored."`

### 2.4 Exponential Backoff & Manual Retry
- If an active API request fails due to packet loss, the client initiates automatic retries using an **Exponential Backoff algorithm** (retry at 1s, 2s, 4s, 8s).
- If automatic retries exhaust, an inline error card presents a manual **"Retry Now"** button, allowing field staff to re-trigger the sync once they walk back into an area with cellular signal.

---

## 3. Invalid Input & XSS Defense

To prevent database corruption and Cross-Site Scripting (XSS), input validation is enforced at three distinct boundaries before any SQL transaction executes.

### 3.1 Trace of a Malicious Script Injection Attempt
Consider a compromised or malicious user attempting to bypass frontend forms by submitting a script payload into the Garden Name field via a crafted API POST request:
```json
{
  "name": "<script>alert('hack')</script>",
  "location": "North Sector"
}
```

#### Step 1: Client & Server Zod Interception
Before the payload reaches the Supabase SDK, our isomorphic Zod schema evaluates the string against our strict anti-script regex (`/^[^<>]*$/`) and character length rules:
```typescript
// Zod Schema Rule
name: z.string().min(3).max(50).regex(/^[^<>]*$/, "No HTML or script tags allowed")
```
The regex match fails instantly. The transaction is aborted **before initiating a network request to Postgres**.

#### Step 2: Standardized Error Payload Return
The API contract returns an HTTP 400 Bad Request with a structured JSON error payload:
```json
{
  "success": false,
  "status": "validation_error",
  "fields": [
    {
      "field": "gardenName",
      "error": "Garden name is required and cannot contain HTML or script tags"
    }
  ]
}
```

#### Step 3: Database Kernel Defense (Last Line of Defense)
If an attacker somehow bypassed Next.js Server Actions and connected directly to PostgREST using a leaked non-admin JWT, our PostgreSQL database schema enforces length check constraints (`CHECK (char_length(trim(name)) >= 3 AND char_length(name) <= 50)`), while React 19 auto-escapes any special characters during UI rendering.

---

## 4. Concurrency & Race Condition Mitigation

In a collaborative community garden, multiple managers and staff members interact with the same plots and task lists simultaneously. Without concurrency controls, severe data corruption occurs.

### 4.1 The Double-Assignment Race Condition
- **Scenario:** Manager A and Manager B both view Plot A-12, which is currently `"available"`. At 10:00:01 AM, Manager A assigns Plot A-12 to Staff X. At 10:00:02 AM, Manager B assigns Plot A-12 to Staff Y.
- **Without Concurrency Control:** Manager B's request silently overwrites Manager A's assignment. Staff X arrives at the plot only to find Staff Y already working there.

### 4.2 Optimistic Locking via `updated_at` Version Checking
To prevent silent overwrites, all update mutations incorporate **Optimistic Concurrency Control (OCC)** using the `updated_at` timestamp as a version token.
When Manager A opens the edit form, the client stores the current `updated_at` timestamp (e.g., `2026-07-08T07:00:00Z`). When submitting the update, the Supabase SDK query explicitly predicates upon that exact timestamp:

```typescript
// Optimistic Concurrency Control Mutation
const { data, error } = await supabase
  .from('garden_plots')
  .update({
    assigned_to: 'staff-y-uuid',
    availability_status: 'assigned',
    updated_at: new Date().toISOString()
  })
  .eq('id', 'plot-a12-uuid')
  .eq('updated_at', '2026-07-08T07:00:00Z') // Must match version when form was opened
  .select()
  .single();
```

#### Resulting Behavior:
1. Manager A's request executes first. The row's `updated_at` changes to `10:00:01 AM`.
2. Manager B's request executes at `10:00:02 AM`. Because the database row's `updated_at` no longer matches `07:00:00Z`, the query matches **0 rows**.
3. PostgREST returns an empty data set / error.
4. The client UI catches the mismatch and presents Manager B with a clean conflict resolution modal:  
   `"Conflict Detected: Plot A-12 was just modified by another manager. The plot is now assigned to Marcus Vance. Would you like to refresh and review the new status?"`
