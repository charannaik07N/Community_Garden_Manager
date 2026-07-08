# Enterprise Design System — Monochromatic Corporate Standard
**Ticket:** ENG-139921  
**Epic:** Core Infrastructure Overhaul  
**Phase:** Capstone 1 Architecture Planning  
**Role:** Senior Staff Software Architect & Principal Full Stack Engineer  

---

## 1. Design System Philosophy & Governance

The Community Garden Manager enforces a **Clean Monochromatic Corporate Design System** built on top of Tailwind CSS v4 and Shadcn UI primitives. To maintain visual authority, eliminate UI clutter, and guarantee universal accessibility across diverse agricultural field environments, this design system establishes strict architectural rules:

> [!IMPORTANT]
> **Zero Arbitrary Hex Colors Policy:** Developers are strictly prohibited from using random or hardcoded hex colors (e.g., `#3b82f6`, `#ff5722`, `#00ff00`) in markup, style blocks, or configuration files. All styling MUST derive exclusively from semantic design tokens defined in this document.

---

## 2. Semantic Color Token System

The color system is strictly monochrome, relying on high-contrast neutral slate tones, pure black, and pure white. Every color is mapped to a semantic design token that dynamically adapts between Light Mode and Dark Mode without requiring conditional code changes.

| Semantic Token | Tailwind Variable | Light Mode Mapping | Dark Mode Mapping | Architectural Purpose & Usage |
| :--- | :--- | :--- | :--- | :--- |
| **`background`** | `--background` | Pure White (`#ffffff`) | Pure Black (`#000000`) | Main page and viewport background container. |
| **`surface`** | `--card` / `--surface` | Off-White / Slate-50 (`#f8fafc`) | Slate-950 (`#020617`) | Elevated cards, side drawers, modals, and navigation headers. |
| **`foreground`** | `--foreground` | Pure Black (`#000000`) | Pure White (`#ffffff`) | Primary high-contrast body text, headings, and primary icons. |
| **`primary`** | `--primary` | Pure Black (`#000000`) | Pure White (`#ffffff`) | Primary action buttons, active tab indicators, and key focus rings. |
| **`secondary`** | `--secondary` | Slate-100 (`#f1f5f9`) | Slate-800 (`#1e293b`) | Secondary action buttons, badge containers, and hover states. |
| **`border`** | `--border` | Slate-200 (`#e2e8f0`) | Slate-800 (`#1e293b`) | Structural dividers, card outlines, and table cell boundaries. |
| **`muted`** | `--muted` | Slate-100 (`#f1f5f9`) | Slate-900 (`#0f172a`) | Subtle backgrounds, secondary metadata text, and disabled containers. |
| **`disabled`** | `--disabled` | Slate-300 (`#cbd5e1`) | Slate-700 (`#334155`) | Inactive inputs, disabled button states, and unselectable plot grids. |
| **`error`** | `--destructive` | High-Contrast Charcoal (`#1e293b`) | High-Contrast Light (`#f8fafc`) | Validation failure borders, error alert banners, and destructive action buttons (styled with monochrome bold border patterns or icons). |
| **`success`** | `--success` | Neutral Bold Slate (`#0f172a`) | Neutral Slate-100 (`#f1f5f9`) | Task completion badges, positive status alerts, and confirmation dialogs. |

---

## 3. Standardized Spacing System

To ensure mathematical visual rhythm and prevent layout inconsistencies across different developer teams, layout spacing is restricted to a **Base-4 Exponential Scale**. No arbitrary spacing values (such as `13px` or `27px`) are permitted.

| Spacing Scale | Metric | Tailwind Tokens | Component Architectural Usage |
| :--- | :--- | :--- | :--- |
| **`4px`** | Micro | `p-1`, `m-1`, `gap-1` | Tight padding inside status badges (`[Assigned]`, `[Active]`), icon-to-label gaps, and table cell borders. |
| **`8px`** | Small | `p-2`, `m-2`, `gap-2` | Standard spacing between form inputs and their associated labels, or gap spacing between inline action buttons. |
| **`16px`** | Medium | `p-4`, `m-4`, `gap-4` | Default internal padding for interactive cards, dialog boxes, form input heights, and standard list row height. |
| **`32px`** | Large | `p-8`, `m-8`, `gap-8` | Separation between major functional modules (e.g., separating "Plant Records" from "Maintenance Tasks") and container padding. |
| **`64px`** | Macro | `p-16`, `m-16`, `gap-16` | Top-level page container margins, section dividers, and hero banner padding across desktop breakpoints. |

---

## 4. Component Architectural Rules

### 4.1 Buttons & Controls
- **Consistent Padding:** All standard action buttons must apply exact medium spacing (`px-4 py-2` / 16px horizontal, 8px vertical) to maintain uniform component dimensions.
- **Keyboard Accessible:** Every button must be natively focusable (`tabIndex={0}` or native `<button>`) and respond cleanly to both `ENTER` and `SPACE` key activation.
- **ARIA Labels:** Icon-only buttons (e.g., plot filter toggles or delete trash icons) MUST include explicit descriptive `aria-label` attributes:
  ```jsx
  <button aria-label="Delete garden plot A-12" className="p-2 border border-border rounded">
    <TrashIcon className="w-4 h-4" aria-hidden="true" />
  </button>
  ```
- **Minimum Touch Target:** All clickable elements must enforce a minimum hit area of **44x44px** (`min-h-[44px] min-w-[44px]`) to support gardeners wearing field work gloves.

---

### 4.2 Inputs & Form Elements
- **Visible Labels:** Placeholder text is never a substitute for an input label. Every form control requires a persistent, visible `<label>` bound via `htmlFor` matching the input's `id`.
- **Validation States:** When an input fails Zod schema validation, the input border must transition to high-contrast error styling and set `aria-invalid="true"`.
- **Error Message Linking:** Validation error text must render directly below the input and be programmatically linked via `aria-describedby` so screen readers announce the error immediately upon focus:
  ```jsx
  <label htmlFor="plot-number" className="text-sm font-medium text-foreground">Plot Number</label>
  <input
    id="plot-number"
    aria-invalid={!!errors.plotNumber}
    aria-describedby={errors.plotNumber ? "plot-number-error" : undefined}
    className="p-2 border border-border bg-background text-foreground"
  />
  {errors.plotNumber && (
    <p id="plot-number-error" role="alert" className="text-sm font-semibold text-foreground mt-1">
      {errors.plotNumber.message}
    </p>
  )}
  ```

---

### 4.3 Cards & Containers
- **Consistent Spacing:** Cards representing garden areas or plots must apply uniform internal padding (`p-4` for compact list views; `p-8` for detailed modal views).
- **Responsive Layout:** Cards must never use fixed pixel widths. They must expand flexibly within CSS grid containers (`grid-cols-1 md:grid-cols-2 lg:grid-cols-3`) with standardized `gap-4` (16px) or `gap-8` (32px) separation.
- **Border Authority:** Separation is achieved through crisp 1px neutral borders (`border border-border bg-surface`) rather than heavy drop shadows, preserving the clean monochrome aesthetic.

---

## 5. Accessibility (a11y) Architecture

The design system is engineered from the ground up to achieve a **guaranteed 100% Lighthouse Accessibility Score** and comply with **WCAG 2.1 AA/AAA** standards:
- **Contrast Ratios:** Text rendered in `text-foreground` against `bg-background` or `bg-surface` achieves a minimum contrast ratio of **7:1** (exceeding the AAA baseline of 7:1 for normal text and 4.5:1 for large text).
- **Screen Reader Support:** All asynchronous status updates (such as saving plot assignments or checking off maintenance duties) utilize semantic ARIA live regions (`aria-live="polite"` for toast notifications; `aria-live="assertive"` for critical network errors).
- **Keyboard Navigation Standard:**
  - **`TAB` Navigation:** Sequential, logical focus progression from top-to-bottom, left-to-right.
  - **`ENTER` / `SPACE` Actions:** Activates buttons, toggles checkboxes, and opens accordion cards.
  - **`ESC` Closing:** Global event listeners on all modals, side drawers, and dropdown menus instantly close the overlay and restore focus to the triggering element when `Escape` is pressed.
  - **Focus Trapping:** Active dialogs trap keyboard focus inside the modal container, preventing assistive technologies from accidentally navigating into background page content.

---

## 6. Responsive Design Strategy

The application layout must adapt seamlessly across three core device breakpoints withouthorizontal scrolling or layout breakage:

```mermaid
graph LR
    A[Mobile Breakpoint<br>< 768px] -->|1-Column Stack<br>44px Touch Targets| B[Tablet Breakpoint<br>768px - 1023px]
    B -->|2-Column Grid<br>Collapsed Navigation| C[Desktop Breakpoint<br>1280px+]
    C -->|3+ Column Grid<br>Expanded Sidebar & Panels| A
```

1. **Mobile Breakpoint (`< 768px`):**
   - Single-column vertical stack (`grid-cols-1`).
   - Navigation collapses into an accessible, touch-friendly side drawer or bottom bar.
   - All interactive touch targets strictly enforce the 44x44px minimum hit area.
2. **Tablet Breakpoint (`768px - 1023px`):**
   - Two-column adaptive grid (`md:grid-cols-2`) for plot cards and maintenance lists.
   - Form groups display side-by-side where appropriate (e.g., Plot Number next to Surface Size).
3. **Desktop Breakpoint (`1280px+`):**
   - Multi-column enterprise dashboard layout (`lg:grid-cols-3` or `xl:grid-cols-4`).
   - Persistent sidebar navigation and split-panel master-detail views (e.g., selecting a garden area on the left instantly renders its plot grid on the right).
