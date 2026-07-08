# Accessibility (a11y) Architecture — 100% Lighthouse Score Plan
**Ticket:** ENG-139921  
**Epic:** Core Infrastructure Overhaul  
**Phase:** Capstone 1 Architecture Planning  
**Role:** Senior Staff Software Architect & Principal Full Stack Engineer  

---

## 1. Accessibility Commitment & WCAG 2.1 AA/AAA Standards

The Community Garden Manager mandates a guaranteed **100/100 Lighthouse Accessibility Score** across every route, modal, and interactive workflow. Accessibility is not treated as an afterthought or a compliance checklist; it is an foundational architectural requirement designed to support gardeners of all physical, visual, and cognitive abilities, including elderly volunteers and visually impaired community members.

---

## 2. Interactive Component Architecture

### 2.1 Buttons & Interactive Controls
Every clickable element must be operable via assistive technology and keyboards without mouse interaction:
- **ARIA Labels:** Icon-only buttons (such as trash cans for plot removal or filters for task lists) MUST include explicit descriptive ARIA labels:
  ```jsx
  // REQUIRED: Descriptive label for assistive screen readers
  <button aria-label="Delete garden plot A-12" className="...">
    <TrashIcon className="w-4 h-4" aria-hidden="true" />
  </button>
  ```
- **Keyboard Navigation:** All buttons, cards, and custom dropdowns must be natively focusable (`tabIndex={0}`) and respond to both `ENTER` and `SPACE` key activation.
- **High-Contrast Focus States:** Focus rings must be distinctly visible against monochrome backgrounds. We enforce a standardized Tailwind ring token:
  ```css
  /* Enforced focus ring across all interactive elements */
  .focus-ring {
    @apply focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-black focus-visible:ring-offset-2 dark:focus-visible:ring-white;
  }
  ```
- **Touch Target Size:** To accommodate field staff wearing work gloves or elderly users on touchscreen devices, all interactive hit areas must meet the **44x44px minimum touch target** standard (`min-h-[44px] min-w-[44px]`).

---

### 2.2 Forms & Validation Accessibility
Forms represent the primary data entry boundary. Their structure must provide clear, programmatic context:
- **Explicit Label Association:** Every input, select, and textarea must be programmatically bound to a `<label>` via `htmlFor` and `id` matching:
  ```jsx
  <label htmlFor="plot-number" className="text-sm font-medium">Plot Number</label>
  <input id="plot-number" name="plotNumber" type="text" className="..." />
  ```
- **Error Message Linking (`aria-describedby`):** When Zod validation fails, the error message is linked directly to the input. This causes screen readers to immediately announce the exact error when the user focuses on the invalid field:
  ```jsx
  <input
    id="garden-name"
    aria-invalid={!!errors.gardenName}
    aria-describedby={errors.gardenName ? "garden-name-error" : undefined}
  />
  {errors.gardenName && (
    <p id="garden-name-error" role="alert" className="text-sm font-semibold text-foreground mt-1">
      {errors.gardenName.message}
    </p>
  )}
  ```
- **Field Grouping:** Related checkboxes (e.g., filtering plots by soil type) or radio buttons must be grouped inside a `<fieldset>` with a descriptive `<legend>`.

---

### 2.3 Keyboard Navigation & Shortcut Architecture
- **TAB Navigation:** Logical, predictable sequential focus order from top-to-bottom, left-to-right. `tabIndex` values greater than `0` are strictly prohibited to prevent focus jumping.
- **ENTER / SPACE Actions:** Modals, accordions, and custom cards toggle cleanly on keypress.
- **ESC Key Closing:** All overlays, side drawers, modals, and dropdown menus must attach a global `keydown` listener that instantly closes the component and restores focus to the triggering button upon pressing `Escape`.
- **Focus Trapping:** When a modal (e.g., "Assign Maintenance Task") opens, focus is programmatically trapped inside the dialog using Radix UI primitives. Users cannot accidentally TAB out of the modal into the background page.

---

### 2.4 Screen Reader Status Announcements (`aria-live`)
Because Next.js App Router and React 19 perform asynchronous background data fetching and optimistic UI mutations without full page reloads, screen readers must be notified of dynamic state changes:
- **Polite Live Regions (`aria-live="polite"`):** Used for non-disruptive background updates, such as toast notifications ("Plot A-12 successfully assigned to Marcus Vance") or search filter result counts ("Showing 14 available plots").
- **Assertive Live Regions (`aria-live="assertive"`):** Reserved for urgent operational alerts or network failure warnings ("Error: Offline connection detected. Changes queued locally.").

---

## 3. Enterprise Monochrome Design & Spacing Enforcement

To maintain our enterprise monochrome aesthetic while guaranteeing readability, strict visual rules apply:

### 3.1 High Contrast Ratios (WCAG AAA Target)
- Regular text against white or black backgrounds must achieve a **minimum contrast ratio of 7:1** (exceeding the 4.5:1 AA baseline).
- Gray secondary text (`text-muted-foreground`) is calibrated to `#525252` on light backgrounds (4.6:1 contrast) and `#a3a3a3` on dark backgrounds (5.2:1 contrast).

### 3.2 Standardized Spacing Scale (4px Base Grid)
Consistency in layout rhythm prevents cognitive overload and navigational confusion:
- **4px (`gap-1`, `p-1`):** Tight padding for inline status badges (`[Assigned]`, `[Thriving]`).
- **8px (`gap-2`, `p-2`):** Spacing between form labels and input boxes, ensuring clear visual association.
- **16px (`gap-4`, `p-4`):** Standard padding inside plot cards and between dashboard list rows.
- **32px (`gap-8`, `p-8`):** Separation between major functional modules (e.g., separating "Plant Records" from "Pending Tasks").
- **64px (`gap-16`, `p-16`):** Macro page margins and section dividers.

---

## 4. Quality Assurance & Automated Testing Plan

To ensure the 100% Lighthouse Accessibility score never regresses during future feature sprints, a three-part testing pipeline is mandated:
1. **Automated Unit Testing (`jest-axe`):** Every UI component in the `/components` directory must include a unit test asserting zero accessibility violations:
   ```typescript
   expect(await axe(render(<PlotCard plot={mockPlot} />).container)).toHaveNoViolations();
   ```
2. **CI/CD Lighthouse Assertions:** GitHub Actions CI pipelines run headless Lighthouse CI against all staged Next.js routes. Any PR introducing an accessibility score `< 100` is automatically blocked from merge.
3. **Manual Audit Checklist:** Before major releases, engineers must conduct a complete keyboard-only walkthrough (unplugging the mouse) and test core flows using NVDA (Windows) or VoiceOver (macOS).
