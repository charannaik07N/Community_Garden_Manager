# Enterprise Telemetry, Audit Logging & Observability Plan
**Ticket:** ENG-139921  
**Epic:** Core Infrastructure Overhaul  
**Phase:** Capstone 1 Architecture Planning  
**Role:** Senior Staff Software Architect & Principal Full Stack Engineer  

---

## 1. Dual-Stream Telemetry & Audit Architecture

To maintain complete operational visibility, enforce security compliance, and analyze user workflows across the community garden facility, the architecture implements a **Dual-Stream Telemetry Model**:

```mermaid
graph TD
    A[User Action / Mutation] -->|Client-Side Event| B[Telemetry SDK / Console Stream]
    A -->|Server-Side Transaction| C[PostgreSQL Audit Trigger]
    B -->|Realtime Monitoring| D[DevOps / Observability Console]
    C -->|Immutable Persistence| E[activity_logs Table]
```

1. **Stream 1: Realtime Observability & Console Telemetry (Client/Edge):**
   - Lightweight event logging executed immediately upon user interaction.
   - Provides immediate feedback in developer consoles, staging environments, and production monitoring dashboards (e.g., Datadog, Sentry, or PostHog).
2. **Stream 2: Immutable Database Audit Ledger (`activity_logs` Table):**
   - Persistent, tamper-proof audit trail stored directly inside PostgreSQL.
   - Used for administrative oversight, security compliance audits, and investigating unauthorized data modifications.

---

## 2. Standardized Telemetry Event Schema

Every telemetry event generated within the application must conform to a strict TypeScript interface:

```typescript
export interface TelemetryEvent {
  timestamp: string;      // ISO 8601 UTC timestamp
  userId: string;         // UUID of the authenticated actor
  userRole: 'admin' | 'manager' | 'staff';
  module: 'GardenManagement' | 'PlotAssignment' | 'PlantTracking' | 'TaskTracking' | 'SystemAuth';
  action: string;         // Verb-Noun identifier (e.g., CREATE_GARDEN, UPDATE_PLOT_STATUS)
  entityType: string;     // Database table name or domain concept
  entityId?: string;      // UUID of the affected record
  metadata?: Record<string, any>; // Sanitized JSON payload (e.g., delta changes)
}
```

---

## 3. Key Event Specifications & Simulation Logs

### 3.1 Event: Garden Created
Triggered when a Manager or Admin successfully initializes a new garden area in the facility.
- **Module:** `GardenManagement`
- **Action:** `CREATE_GARDEN`
- **Simulation Console Output:**
  ```javascript
  console.log(
    "[Analytics] Event: Garden Created | User: 550e8400-e29b-41d4-a716-446655440001 | Role: manager | Module: GardenManagement | Action: CREATE_GARDEN | Entity: garden_areas (id: 660e8400-e29b-41d4-a716-446655440002) | Timestamp: 2026-07-08T07:15:00.000Z"
  );
  ```

---

### 3.2 Event: Plot Updated
Triggered when a plot's soil type, surface size, or availability status is modified, or when a staff member is assigned to the bed.
- **Module:** `PlotAssignment`
- **Action:** `UPDATE_PLOT_STATUS`
- **Simulation Console Output:**
  ```javascript
  console.log(
    "[Analytics] Event: Plot Updated | User: 550e8400-e29b-41d4-a716-446655440001 | Role: manager | Module: PlotAssignment | Action: UPDATE_PLOT_STATUS | Entity: garden_plots (id: 770e8400-e29b-41d4-a716-446655440003) | Metadata: { old_status: 'available', new_status: 'assigned', assigned_to: 'a0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11' } | Timestamp: 2026-07-08T07:16:30.000Z"
  );
  ```

---

### 3.3 Event: Task Completed
Triggered when a field staff member marks a maintenance task (such as pruning, watering, or fence repair) as completed.
- **Module:** `TaskTracking`
- **Action:** `COMPLETE_TASK`
- **Simulation Console Output:**
  ```javascript
  console.log(
    "[Analytics] Event: Task Completed | User: a0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11 | Role: staff | Module: TaskTracking | Action: COMPLETE_TASK | Entity: maintenance_tasks (id: 880e8400-e29b-41d4-a716-446655440004) | Metadata: { plot_id: '770e8400-e29b-41d4-a716-446655440003', completion_notes: 'Pruned suckers and staked vines.' } | Timestamp: 2026-07-08T07:17:00.000Z"
  );
  ```

---

## 4. Security & Privacy Safeguards

To prevent sensitive data leaks and ensure compliance with privacy regulations (GDPR / CCPA):
1. **PII Masking & Exclusion:**
   - User passwords, authentication tokens, email addresses, and personal phone numbers are strictly prohibited inside telemetry metadata payloads.
   - Only non-sensitive operational identifiers (UUIDs, plot numbers, botanical names) are logged.
2. **Sanitization Before Logging:**
   - If user-submitted notes or descriptions are included in audit logs, they are passed through Zod regex filters to strip potential XSS strings before being written to the console or database.
3. **Log Retention & Purging:**
   - As outlined in the Database Schema plan, hot transactional logs in `activity_logs` are purged after 12 months following archival to cold storage, preventing database bloat while maintaining long-term compliance records.
