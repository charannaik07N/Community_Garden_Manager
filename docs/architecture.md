# Community Garden Manager — Enterprise Architecture Plan
**Ticket:** ENG-139921  
**Epic:** Core Infrastructure Overhaul  
**Phase:** Capstone 1 Architecture Planning  
**Role:** Senior Staff Software Architect & Principal Full Stack Engineer  

---

## 1. Executive Summary & Problem Statement

The **Community Garden Manager** currently relies on fragmented paper records and standalone Excel spreadsheets. This legacy approach has introduced severe operational bottlenecks and data integrity failures:
- **Data Loss:** Physical records are damaged or misplaced, and spreadsheet files suffer from accidental overwrites without versioning.
- **Slow Operations:** Locating plot assignments, maintenance histories, and plant health records requires manual cross-referencing across disparate sheets.
- **Duplicate Records:** Without centralized database constraints, multiple profiles exist for the same staff members and garden plots are frequently double-assigned.
- **No Centralized Access:** Field staff and remote managers cannot view real-time garden status simultaneously.
- **Poor Reliability in Outdoor Environments:** Garden staff operating in rural or outdoor plot locations frequently experience degraded, intermittent, or complete loss of cellular internet connectivity.

### Architectural Solution
This document defines a cloud-native, centralized, and resilient enterprise architecture leveraging **Next.js 15 App Router** and the **Supabase (PostgreSQL)** platform. The architecture implements strict relational normalization, Row Level Security (RLS), optimistic offline caching, and an enterprise monochrome design system to guarantee high performance and reliability across all garden operations.

---

## 2. Core System Priorities

The architecture is designed around five non-negotiable enterprise priorities, ranked by operational criticality:

```mermaid
graph TD
    A[1. Reliability] -->|Offline Caching & Optimistic UI| B[2. Security]
    B -->|Zero-Trust RLS & RBAC| C[3. Performance]
    C -->|Slow 3G Optimization & Indexing| D[4. Accessibility]
    D -->|100% Lighthouse WCAG AA/AAA| E[5. Scalability]
    E -->|3NF Postgres & Edge CDN| A
```

1. **Reliability (Primary):** The system must function seamlessly during intermittent network outages. Data entry in the field must never be lost. Failed mutations are queued locally and replayed upon network restoration.
2. **Security:** Zero-trust architecture enforced at the database kernel level via Supabase Row Level Security (RLS). Role-Based Access Control (RBAC) strictly isolates Admin, Manager, and Staff capabilities.
3. **Performance:** Optimized for throttled 3G networks (400 kbps downlink, 400ms latency). Target Core Web Vitals: Largest Contentful Paint (LCP) < 2.5s, First Input Delay (FID) < 100ms, Cumulative Layout Shift (CLS) < 0.1.
4. **Accessibility:** Guaranteed 100% Lighthouse Accessibility score. Full keyboard navigation, screen reader compatibility, ARIA live announcements, and high-contrast monochrome design tokens.
5. **Scalability:** Normalized 3NF PostgreSQL database design supporting tens of thousands of plots, plant histories, and telemetry logs with sub-10ms query execution times via strategic B-Tree indexing.

---

## 3. Technology Stack & Architectural Matrix

| Layer | Technology | Architectural Justification |
| :--- | :--- | :--- |
| **Frontend Framework** | **Next.js 15 App Router** | Utilizes React Server Components (RSC) to minimize client bundle size and deliver instant initial page loads. Server Actions are used for secure server-side mutations. |
| **UI Library** | **React 19** | Implements concurrent rendering, optimistic state transitions (`useOptimistic`), and enhanced form handling for seamless user experiences. |
| **Styling & Tokens** | **Tailwind CSS v4** | Strict design token enforcement. Configured with an enterprise monochrome palette and standardized spacing scales. Zero arbitrary hex values permitted. |
| **Component Primitives** | **Shadcn UI & Radix UI** | Unstyled, headless component primitives providing out-of-the-box WAI-ARIA compliance, focus trapping, and keyboard navigation. |
| **Iconography** | **Lucide Icons** | Lightweight, SVG-based tree-shakable icon library ensuring minimal bundle footprint and consistent stroke widths. |
| **Backend Platform** | **Supabase Platform** | Managed PostgreSQL database, PostgREST API layer, Realtime WebSocket subscriptions, and GoTrue authentication gateway. |
| **Database Engine** | **PostgreSQL** | Relational data integrity, ACID compliance, custom ENUM types, JSONB metadata storage, and robust indexing capabilities. |
| **Authentication** | **Supabase Auth** | Secure JSON Web Token (JWT) issuance integrated directly with PostgreSQL session context (`auth.uid()`) for RLS evaluation. |
| **Authorization** | **Supabase RLS** | Row-level security policies executing inside the PostgreSQL database engine, ensuring data isolation regardless of API access point. |
| **Client State** | **Zustand** | Lightweight, high-performance client state management for UI preferences, active filters, offline mutation queues, and user session caching. |
| **Form Management** | **React Hook Form** | Uncontrolled form validation minimizing component re-renders during high-frequency data entry in complex garden forms. |
| **Schema Validation** | **Zod** | Isomorphic runtime schema validation. Enforces strict typing and sanitization rules at both UI form boundaries and API request payloads. |

---

## 4. High-Level System Architecture Diagram

```mermaid
graph TB
    subgraph Client_Layer ["Client Layer (Next.js 15 / React 19)"]
        UI["Shadcn UI & Tailwind v4 Monochrome"]
        RHF["React Hook Form + Zod Validation"]
        Zustand["Zustand State & Offline Mutation Queue"]
        SWR["Data Cache & Optimistic UI Layer"]
    end

    subgraph Network_Layer ["Network & Edge Gateway"]
        CDN["Edge CDN & Static Caching"]
        REST["PostgREST HTTPS API (JSON)"]
        WS["Supabase Realtime WebSocket"]
    end

    subgraph Supabase_Platform ["Supabase Backend Platform"]
        Auth["Supabase Auth (JWT / GoTrue)"]
        API_Gateway["API Gateway & Schema Inspection"]
        
        subgraph Postgres_Database ["PostgreSQL Database Engine"]
            RLS["Row Level Security (RLS) Engine"]
            Tables["Normalized 3NF Tables (6 Core Entities)"]
            Triggers["Automated Triggers (updated_at & Audit)"]
        end
    end

    UI --> RHF
    RHF -->|Validate Input| Zustand
    Zustand -->|Read/Write| SWR
    SWR -->|HTTPS Requests| CDN
    CDN -->|API Queries| REST
    SWR -->|Realtime Subscriptions| WS
    
    REST --> API_Gateway
    WS --> API_Gateway
    API_Gateway --> Auth
    Auth -->|Inject auth.uid()| RLS
    RLS -->|Evaluate RBAC Policies| Tables
    Tables --> Triggers
```

---

## 5. Offline & Reliability Strategy

Because garden staff frequently work in outdoor agricultural areas with poor cellular reception, the architecture incorporates a robust offline-first resiliency model:

1. **Read Caching (Stale-While-Revalidate):**
   - All GET queries executed via the Supabase client SDK are cached locally using client-side data persistence (Zustand backed by `IndexedDB`/`localStorage`).
   - When a staff member opens a garden plot or maintenance list offline, the UI instantly renders the most recent cached snapshot with an informational offline badge.
2. **Optimistic UI Mutations:**
   - When a user updates a plot status or completes a maintenance task, the UI updates immediately via React 19 `useOptimistic` transitions.
   - The user experiences zero latency, even on throttled 3G networks.
3. **Offline Mutation Queue:**
   - If a network write fails due to connectivity loss, the mutation payload (action, table, data, timestamp) is pushed onto a persistent Zustand offline queue.
   - An automated background listener monitors network restoration (`window.addEventListener('online')`) and sequentially replays queued mutations against the Supabase API.
4. **Conflict Resolution:**
   - Database records utilize `updated_at` timestamps. If a queued offline mutation attempts to overwrite a record modified by another manager during the offline window, the server returns a version mismatch error, prompting the user with a clean merge resolution dialog.

---

## 6. Enterprise Monochrome Design System Rules

To maintain an authoritative, clean, corporate, and highly accessible aesthetic, the application strictly adheres to an **Enterprise Monochrome** design system enforced via Tailwind CSS v4 design tokens.

### Strict Color Rules
- **No Random Hex Colors:** Developers are strictly prohibited from using arbitrary hex values (e.g., `#3b82f6`, `#ff5722`) in component markup or stylesheets.
- **Palette Tokens:** All UI elements must derive from standardized monochrome neutral tokens:
  - `bg-background` (Pure White `#ffffff` in Light Mode, Pure Black `#000000` in Dark Mode)
  - `text-foreground` (Pure Black `#000000` in Light Mode, Pure White `#ffffff` in Dark Mode)
  - `bg-muted` / `text-muted-foreground` (Neutral Slate grays for secondary hierarchy and disabled states)
  - `border-border` (High-contrast neutral divider lines)
  - `ring-ring` (High-contrast focus indicator rings)

### Standardized Spacing Scale
Layouts must adhere strictly to a base-4 grid system to guarantee visual rhythm and consistency across all modules:
- **4px (`gap-1`, `p-1`, `m-1`):** Micro-spacing between icon and button label, or tight badge padding.
- **8px (`gap-2`, `p-2`, `m-2`):** Standard spacing between form inputs and labels, or internal list item padding.
- **16px (`gap-4`, `p-4`, `m-4`):** Default component padding, card padding, and spacing between form groups.
- **32px (`gap-8`, `p-8`, `m-8`):** Major section dividers, container padding, and spacing between layout columns.
- **64px (`gap-16`, `p-16`, `m-16`):** Page-level container margins and hero section spacing.

---

## 7. Architectural Governance & Quality Assurance

To ensure long-term maintainability and prevent structural degradation, the codebase is governed by strict engineering standards:
- **Zero ESLint Warnings Policy:** All code must pass strict TypeScript linting and accessibility rules (`eslint-plugin-jsx-a11y`) without warnings before CI/CD merge approval.
- **Strict TypeScript Boundaries:** `any` types are prohibited. All Supabase database responses must be typed using auto-generated database definitions (`Database` type generated from Supabase CLI).
- **Separation of Concerns:**
  - `app/`: Next.js App Router layout, page routing, and metadata definitions.
  - `components/`: Reusable, stateless UI primitives and domain-specific composite components.
  - `lib/supabase/`: Singleton Supabase client initialization, database type definitions, and API query wrappers.
  - `lib/validations/`: Shared Zod validation schemas used across both client forms and server mutation boundaries.
  - `store/`: Zustand state stores and offline mutation queue management.
