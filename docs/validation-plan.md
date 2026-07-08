# Data Validation, Input Sanitization & XSS Security Plan
**Ticket:** ENG-139921  
**Epic:** Core Infrastructure Overhaul  
**Phase:** Capstone 1 Architecture Planning  
**Role:** Senior Staff Software Architect & Principal Full Stack Engineer  

---

## 1. Three-Tier Defense-In-Depth Validation Architecture

To guarantee absolute data integrity and prevent malicious payload injection, the Community Garden Manager implements a rigorous **Three-Tier Validation Architecture**:

```mermaid
graph LR
    A[Tier 1: Client UI] -->|React Hook Form + Zod| B[Tier 2: API Boundary]
    B -->|Zod Isomorphic Schema| C[Tier 3: Database Kernel]
    C -->|Postgres CHECK / ENUM| D[(Supabase Storage)]
```

1. **Tier 1: Client UI Boundary (React Hook Form + Zod):**
   - Provides instant, zero-latency feedback to garden staff during data entry.
   - Prevents invalid form submissions from triggering unnecessary network requests over slow cellular connections.
2. **Tier 2: API & Mutation Boundary (Next.js Server Actions / SDK Wrappers):**
   - Re-validates all incoming payloads using isomorphic Zod schemas before transmitting queries to the Supabase PostgREST API.
   - Prevents bypassing client UI validation via browser developer tools, cURL, or automated scripts.
3. **Tier 3: Database Kernel Boundary (PostgreSQL CHECK & ENUM Constraints):**
   - The final line of defense. Enforces strict type checking, non-nullability, string lengths, and domain enums directly inside the Postgres storage engine.

---

## 2. XSS Security & Sanitization Strategy

Cross-Site Scripting (XSS) represents a critical security threat, particularly when garden managers input open-ended text such as plot descriptions, maintenance instructions, or botanical notes.

### Attack Vector Analysis & Interception
Consider a malicious actor attempting to inject a DOM clobbering or script execution payload into the Garden Name input:
```html
<script>alert("hack")</script> Or <img src="x" onerror="alert(1)">
```

#### Step-by-Step Defense Trace:
1. **Zod Regex Interception:** Our string validation schemas enforce strict character whitelisting and explicitly reject HTML tags using regex patterns (`/^[^<>]*$/`). When the user submits `<script>alert("hack")</script>`, Zod immediately throws a validation exception.
2. **React Auto-Escaping:** If historical legacy data containing HTML characters is rendered in the UI, React 19 automatically escapes all strings to benign text entities (`&lt;script&gt;`), rendering browser execution impossible.
3. **Server-Side Sanitization:** For rich text fields (if introduced in future phases), payloads are passed through `DOMPurify` on the server before database persistence to strip all active JavaScript event handlers (`onload`, `onerror`, `onclick`).

---

## 3. Comprehensive Zod Schemas

```typescript
import { z } from 'zod';

// ============================================================================
// 1. SHARED SANITIZATION RULES
// ============================================================================
const noScriptRegex = /^[^<>]*$/;
const safeString = (min: number, max: number, fieldName: string) =>
  z.string({ required_error: `${fieldName} is required` })
    .trim()
    .min(min, `${fieldName} must be at least ${min} characters`)
    .max(max, `${fieldName} cannot exceed ${max} characters`)
    .regex(noScriptRegex, `${fieldName} cannot contain HTML tags or script elements`);

// ============================================================================
// 2. ENUM SCHEMAS
// ============================================================================
export const UserRoleSchema = z.enum(['admin', 'manager', 'staff']);
export const AreaStatusSchema = z.enum(['active', 'inactive', 'under_maintenance']);
export const PlotStatusSchema = z.enum(['available', 'assigned', 'fallow', 'maintenance']);
export const HealthStatusSchema = z.enum(['thriving', 'healthy', 'needs_attention', 'diseased', 'dead']);
export const TaskPrioritySchema = z.enum(['low', 'medium', 'high', 'urgent']);
export const TaskStatusSchema = z.enum(['pending', 'in_progress', 'completed', 'cancelled']);

// ============================================================================
// 3. ENTITY VALIDATION SCHEMAS
// ============================================================================

// Profiles Schema
export const ProfileSchema = z.object({
  id: z.string().uuid().optional(),
  auth_user_id: z.string().uuid(),
  full_name: safeString(2, 100, 'Full name'),
  email: z.string().email('Invalid email address format'),
  role: UserRoleSchema.default('staff')
});

// Garden Areas Schema
export const GardenAreaSchema = z.object({
  id: z.string().uuid().optional(),
  name: safeString(3, 50, 'Garden name'),
  description: z.string().max(500, 'Description cannot exceed 500 characters').regex(noScriptRegex, 'No HTML allowed').optional().nullable(),
  location: z.string().max(100, 'Location cannot exceed 100 characters').regex(noScriptRegex, 'No HTML allowed').optional().nullable(),
  status: AreaStatusSchema.default('active'),
  created_by: z.string().uuid().optional().nullable()
});

// Garden Plots Schema
export const GardenPlotSchema = z.object({
  id: z.string().uuid().optional(),
  garden_area_id: z.string().uuid({ required_error: 'Garden area selection is required' }),
  plot_number: safeString(1, 20, 'Plot number'),
  size: z.number().positive('Plot size must be greater than 0').max(10000, 'Plot size exceeds realistic limits').optional().nullable(),
  soil_type: z.string().max(50, 'Soil type cannot exceed 50 characters').regex(noScriptRegex, 'No HTML allowed').optional().nullable(),
  availability_status: PlotStatusSchema.default('available'),
  assigned_to: z.string().uuid().optional().nullable()
});

// Plant Records Schema
export const PlantRecordSchema = z.object({
  id: z.string().uuid().optional(),
  plot_id: z.string().uuid({ required_error: 'Associated plot is required' }),
  plant_name: safeString(2, 100, 'Plant name'),
  plant_type: z.string().max(50, 'Plant type cannot exceed 50 characters').regex(noScriptRegex, 'No HTML allowed').optional().nullable(),
  planting_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Date must be in YYYY-MM-DD format')
    .refine((dateStr) => new Date(dateStr) <= new Date(), { message: 'Planting date cannot be in the future' }),
  health_status: HealthStatusSchema.default('healthy'),
  notes: z.string().max(1000, 'Notes cannot exceed 1000 characters').regex(noScriptRegex, 'No HTML allowed').optional().nullable()
});

// Maintenance Tasks Schema
export const MaintenanceTaskSchema = z.object({
  id: z.string().uuid().optional(),
  plot_id: z.string().uuid({ required_error: 'Associated plot is required' }),
  assigned_to: z.string().uuid().optional().nullable(),
  title: safeString(3, 100, 'Task title'),
  description: z.string().max(1000, 'Description cannot exceed 1000 characters').regex(noScriptRegex, 'No HTML allowed').optional().nullable(),
  priority: TaskPrioritySchema.default('medium'),
  status: TaskStatusSchema.default('pending'),
  due_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Date must be in YYYY-MM-DD format').optional().nullable()
});
```

---

## 4. Standardized Validation Error Response

When a mutation payload fails validation at either the client or API boundary, the error is caught and transformed into a standardized JSON response matching our API contract:

### Example Malicious Submission
```json
{
  "name": "<script>alert('hack')</script>",
  "status": "active"
}
```

### Formatted Error Response Payload
```json
{
  "success": false,
  "status": "validation_error",
  "fields": [
    {
      "field": "name",
      "error": "Garden name cannot contain HTML tags or script elements"
    }
  ]
}
```

### UI Integration Contract
React Hook Form consumes this `fields` array directly, binding the exact error string to the corresponding input element's `aria-describedby` attribute to trigger high-contrast monochrome error styling and screen reader alerts.
