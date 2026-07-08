# Enterprise Performance & Slow 3G Optimization Plan
**Ticket:** ENG-139921  
**Epic:** Core Infrastructure Overhaul  
**Phase:** Capstone 1 Architecture Planning  
**Role:** Senior Staff Software Architect & Principal Full Stack Engineer  

---

## 1. Slow 3G Network Optimization Strategy

Community garden staff frequently operate in rural agricultural locations or large outdoor plots where cellular reception degrades to throttled 3G speeds (**~400 kbps downlink, ~400ms round-trip latency**). In such environments, traditional web applications suffer from multi-second white screens and timeout failures.

### Target Core Web Vitals (Throttled 3G Profile)
- **Largest Contentful Paint (LCP):** `< 2.5 seconds`
- **First Input Delay (FID) / Interaction to Next Paint (INP):** `< 100 milliseconds`
- **Cumulative Layout Shift (CLS):** `< 0.05` (Zero layout shift during slow data hydration)

---

## 2. Payload Minimization & Asset Architecture

To achieve sub-2.5s LCP on 400 kbps connections, total initial page weight must not exceed **150 KB compressed**.

| Optimization Technique | Implementation Standard | Impact on Slow 3G |
| :--- | :--- | :--- |
| **Brotli / Gzip Compression** | Enabled at Edge CDN gateway for all HTML, CSS, JS, and JSON API payloads. | Reduces over-the-wire payload size by **65–78%**. |
| **Tree-Shaking Icons** | Explicit named imports from `lucide-react` (e.g., `import { Leaf, Check, AlertCircle } from 'lucide-react'`). Prohibiting wildcard imports (`import * as Icons`). | Eliminates ~400 KB of unused SVG glyphs from the client JavaScript bundle. |
| **Zero-Dependency Dates** | Prohibiting heavy libraries like `moment.js` or `luxon`. Utilizing native browser `Intl.DateTimeFormat` and lightweight `date-fns` atomic utilities. | Saves **70+ KB** of JavaScript parsing and execution time. |
| **React Server Components (RSC)**| Heavy page layouts, Markdown rendering, and static documentation execute exclusively on the Next.js server. | Zero JavaScript bundle cost shipped to the client for static UI structures. |
| **CSS Token Stripping** | Tailwind CSS v4 compiler strips all unused utility classes, emitting a highly optimized, atomic CSS bundle (< 15 KB). | Instant stylesheet parsing without blocking browser rendering. |

---

## 3. Database Query Optimization & Indexing

Slow networks amplify backend latency. Database queries must execute in **< 10ms** so that network transit time represents the only unavoidable latency.

### 3.1 Prohibiting `SELECT *`
Fetching entire row payloads wastes network bandwidth. Developers must explicitly project only required fields:
```typescript
// BAD: Wastes bandwidth fetching descriptions, soil types, and metadata
const { data } } = await supabase.from('garden_plots').select('*');

// GOOD: Minimal payload projection for dashboard list view
const { data } = await supabase.from('garden_plots').select('id, plot_number, availability_status');
```

### 3.2 Eliminating N+1 Query Bottlenecks via Relational Joins
When displaying a list of plots alongside their assigned staff members and current plant names, developers must never fire iterative loops of API queries. Supabase PostgREST relational joins resolve all dependencies in a single database round-trip:
```typescript
// Single Round-Trip Relational Query (No N+1 Problem)
const { data } = await supabase
  .from('garden_plots')
  .select(`
    id,
    plot_number,
    availability_status,
    profiles:assigned_to (full_name),
    plant_records (plant_name, health_status)
  `)
  .eq('garden_area_id', targetAreaId);
```

---

## 4. Pagination & Lazy Loading Architecture

### 4.1 Cursor-Based vs. Offset Pagination
For unbounded historical tables (`activity_logs`, `plant_records`), traditional offset pagination (`LIMIT 20 OFFSET 1000`) forces PostgreSQL to scan and discard 1,000 rows, causing exponential performance degradation. 

We mandate **Cursor-Based Pagination** using indexed timestamp boundaries:
```typescript
// Cursor-Based Fetching (Sub-millisecond execution regardless of depth)
const { data } = await supabase
  .from('activity_logs')
  .select('id, action, created_at, profiles(full_name)')
  .lt('created_at', lastSeenTimestampCursor)
  .order('created_at', { ascending: false })
  .limit(20);
```

### 4.2 Virtualized UI Rendering
When a manager views a macro-garden area containing **500+ plots**, rendering 500 complex DOM cards simultaneously causes browser UI freezing on low-end mobile devices.
- We implement list virtualization (`@tanstack/react-virtual`).
- The DOM only renders the **12 plot cards visible inside the viewport** (plus a 4-card buffer), maintaining a silky-smooth 60 FPS scrolling frame rate.

---

## 5. Caching Strategy & Instant Feedback

To make the application feel instantaneous on 400ms latency connections, we implement a multi-layered caching hierarchy:

```mermaid
graph TD
    A[User Action / Page Request] -->|Check Local Cache| B[Zustand / SWR Memory Store]
    B -->|Cache Hit: Render Instantly| C[Display UI (< 5ms)]
    B -->|Cache Miss or Stale| D[Next.js Server / Edge Data Cache]
    D -->|Fetch & Revalidate| E[Supabase PostgREST API]
    E -->|Return JSON| D
    D -->|Update Cache| B
```

1. **Stale-While-Revalidate (SWR) Client Caching:**
   - All read queries are cached in memory via Zustand / SWR.
   - When a user navigates between garden areas, the cached data renders **instantly in < 5ms**. A background network request silently checks for updates and seamlessly re-renders only if delta changes occurred.
2. **Optimistic UI Mutations (`useOptimistic`):**
   - When a staff member checks off a maintenance task in the field, the UI does not wait for the 800ms round-trip network response.
   - The checkbox toggles immediately, the progress bar increments, and a background sync pushes the payload to Postgres. If the network drop occurs, the mutation queue preserves the payload for automatic replay.
