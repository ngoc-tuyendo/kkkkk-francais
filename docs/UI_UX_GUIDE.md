# Universal UI/UX Design System & Engineering Guide

> **Tài liệu chuẩn hóa hệ thống thiết kế UI/UX** tổng hợp từ toàn bộ kiến trúc thực tế của app (Dashboard, 2D Interactive Workspace, Structured Flow, Multi-Column Builder, Focus/Flashcard Mode, Data Manager, AI Widget, Settings & iOS/PWA Shell).
>
> **Phạm vi áp dụng:** Được thiết kế **độc lập với domain (app-agnostic)** — có thể copy trực tiếp làm chuẩn thiết kế cho **mọi ứng dụng web, PWA, Electron hoặc iOS/Android Capacitor** bạn xây dựng về sau (SaaS, công cụ làm việc, quản lý dữ liệu, app học tập, AI tool, dashboard cá nhân...).
>
> **Cách dùng cho Developer & AI Agent:** Khi khởi tạo project mới hoặc xây dựng màn hình/component mới, tuân thủ chính xác các nguyên tắc, token, layout blueprint, motion/gesture và checklist bên dưới để mọi app đều có cảm giác gọn gàng, mượt mà, chuẩn native và đồng nhất.

---

## 1. Triết lý thiết kế (7 Core Principles)

1. **Calm, Flat & High-Density (Gọn, phẳng, mật độ thông tin cao):**
   - Nền trang trung tính rất nhạt (`slate-50` / `slate-950`), khối nội dung nổi bằng nền tương phản (`white` / `slate-900`) + viền mảnh `1px` (`slate-200` / `slate-800`) thay vì lạm dụng đổ bóng.
   - Chỉ dùng `shadow-2xs`/`shadow-xs` cho tab đang chọn, `shadow-sm` cho card đang mở hoặc thanh nổi, và `shadow-2xl` cho modal/drawer overlay.
2. **Ultra-Short Microcopy (Tối giản chữ tối đa):**
   - Nhãn nút, tab, tiêu đề ngắn gọn **1–2 từ**: `Save`, `Cancel`, `Add`, `Edit`, `Delete`, `Import`, `Export`, `Copy`, `Retry`, `Reset`, `Fit`, `Back`, `Confirm`.
   - **Không** viết câu giải thích dài dòng, không hiện gợi ý phím tắt thừa trên UI (như `(Ctrl+Enter)`), không lặp chữ bên cạnh icon đã tự giải nghĩa (như nút loa, nút xúc xắc, nút đóng `X`, nút tìm kiếm) — chỉ cần `title` + `aria-label`.
3. **Dual-Theme First (Light + Dark đồng bộ 100%):**
   - Mọi bề mặt, chữ, viền, input, hover, divider, badge và scrollbar đều **bắt buộc** khai báo cặp class Light + `dark:*` (Tailwind v4 `@custom-variant dark (&:where(.dark, .dark *));`).
   - Không bao giờ để sót phần tử chỉ có class Light (đặc biệt hay gặp ở footer modal, `<textarea>`, banner lỗi, `<pre>`).
4. **Mobile-First & Native iOS Feel:**
   - Thiết kế chạy tốt từ `375px` (iPhone) đến màn hình lớn (`max-w-7xl`).
   - Dùng `100dvh`, safe area (`pt-safe`, `pb-safe`, `pb-safe-nav`), bottom sheet kéo xuống để đóng có quán tính spring trên mobile và tự biến hình thành dialog/side panel trên desktop (`md:` / `lg:`).
   - **Không phụ thuộc `hover:`:** Mọi thông tin hoặc thao tác quan trọng phải truy cập được trực tiếp bằng chạm trên mobile.
5. **Single-Focus Progressive Disclosure (Tiết lộ thông tin theo ngữ cảnh):**
   - Danh sách nhiều tầng dùng **Accordion mở từng mục một** (mở mục mới tự đóng mục cũ) để màn hình luôn sạch.
   - Không xếp chồng nhiều modal đè lên nhau: dùng **Sub-view trượt trong cùng 1 modal** (có nút Back `<`) hoặc **Inline Confirmation** (mở rộng ngay tại chỗ) thay cho `window.confirm()`.
   - Ô tìm kiếm phụ ẩn gọn sau nút icon, mở mượt khi cần.
6. **Direct Manipulation & Zero-Lag Motion (Tương tác trực tiếp 60fps):**
   - Mọi animation chỉ animate `transform` và `opacity` (GPU-composited), tôn trọng tuyệt đối `prefers-reduced-motion: reduce`.
   - Các cử chỉ kéo/vuốt (bottom sheet pull-to-dismiss, swipe card, drag node) cập nhật trực tiếp DOM style qua `ref` (zero React re-render khi đang kéo) rồi settle bằng đường cong spring.
7. **Resilient & Offline-First UX (Phản hồi rõ ràng mọi trạng thái):**
   - Luôn có đủ 5 trạng thái: **Loading**, **Empty**, **Error (kèm nút Retry / Open Settings)**, **Success Feedback (Toast)**, và **Undo** cho thao tác xóa dữ liệu quan trọng.

---

## 2. Nền tảng Hệ thống (Design Tokens)

### 2.1. Bảng màu Trung tính (Neutral Surfaces, Borders & Text)

| Vai trò | Light Mode | Dark Mode |
|---|---|---|
| Nền trang / vùng cuộn chính | `bg-slate-50` | `dark:bg-slate-950` |
| Nền card / modal / drawer | `bg-white` | `dark:bg-slate-900` |
| Header / Bottom Nav kính mờ | `bg-white/95 backdrop-blur-md` | `dark:bg-slate-900/95` |
| Nền phụ / nhóm tab / item lồng | `bg-slate-100` hoặc `bg-slate-50/80` | `dark:bg-slate-800` hoặc `dark:bg-slate-800/45` |
| Nền input / textarea / select | `bg-white` | `dark:bg-slate-950` |
| Viền mặc định | `border-slate-200` | `dark:border-slate-800` |
| Viền input / nút outline | `border-slate-200` | `dark:border-slate-700` |
| Viền phân tách nội bộ (`divide-y` / header) | `border-slate-100` | `dark:border-slate-800` |
| Viền card đang mở / hover nổi | `border-slate-300 shadow-sm` | `dark:border-slate-700` |
| Backdrop phủ nền modal/drawer | `bg-slate-950/50 backdrop-blur-xs` | *(giữ nguyên)* |
| Chữ tiêu đề chính (Level 1) | `text-slate-900` | `dark:text-white` hoặc `dark:text-slate-100` |
| Chữ nội dung chính (Level 2) | `text-slate-700` / `text-slate-800` | `dark:text-slate-200` / `dark:text-slate-300` |
| Chữ phụ / metadata (Level 3) | `text-slate-500` | `dark:text-slate-400` |
| Chữ nhạt / placeholder (Level 4) | `text-slate-400` | `dark:text-slate-500` |

### 2.2. Màu Hành động & Trạng thái (Action & Status Tokens)

| Vai trò | Class chuẩn |
|---|---|
| **Primary CTA** (`Save`, `Add`, `Import`, `Confirm`) | `bg-slate-900 dark:bg-blue-600 hover:bg-slate-800 dark:hover:bg-blue-500 text-white` |
| **Disabled CTA** | `disabled:bg-slate-200 dark:disabled:bg-slate-700 disabled:text-slate-400 disabled:cursor-not-allowed` |
| **Secondary / Outline Button** | `bg-white dark:bg-slate-900 border border-slate-200 dark:border-slate-700 text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-slate-800` |
| **Ghost / Cancel Button** | `text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-slate-800` |
| **Active Toggle / Filter Pill (Neutral)** | `bg-slate-900 dark:bg-slate-100 text-white dark:text-slate-900` |
| **Selected Item Highlight** | `bg-blue-50/40 dark:bg-blue-950/30 border-blue-400 dark:border-blue-500 ring-2 ring-blue-500/20` |
| **Danger CTA (`Delete Confirm`, `Stop/Record`)** | `bg-rose-600 hover:bg-rose-700 text-white` |
| **Danger Ghost / Icon Hover** | `text-slate-400 hover:bg-rose-50 dark:hover:bg-rose-950/60 hover:text-rose-600 dark:hover:text-rose-400` |
| **Error Banner** | `bg-rose-50 dark:bg-rose-950/50 border border-rose-200 dark:border-rose-800/80 text-rose-800 dark:text-rose-200` |
| **Success / Completed / Progress** | `bg-emerald-600 dark:bg-emerald-500` · Badge: `bg-emerald-50 dark:bg-emerald-950/60 text-emerald-700 dark:text-emerald-300 border-emerald-200 dark:border-emerald-800` |
| **Warning / Highlight / In-Progress** | `bg-amber-50 dark:bg-amber-950/40 border border-amber-200 dark:border-amber-800 text-amber-900 dark:text-amber-200` |
| **Info / Accent Link** | `text-blue-600 dark:text-blue-400` · Soft box: `bg-blue-50/70 dark:bg-blue-950/35 border-blue-200/70 dark:border-blue-800/70` |

### 2.3. Thang màu Điểm số / Ngưỡng chất lượng (Score Threshold Palette)

Dùng thống nhất cho mọi biểu đồ điểm, gauge, health score, chất lượng dữ liệu hoặc AI evaluation:

| Ngưỡng | Màu chủ đạo | Ứng dụng |
|---|---|---|
| `>= 80` (Tốt / Đạt chuẩn) | `emerald` (`500`/`400`) | Ring, bar, badge xanh lá |
| `65 – 79` (Khá / Ổn định) | `blue` (`500`/`400`) | Ring, bar, badge xanh dương |
| `45 – 64` (Cần chú ý) | `amber` (`500`/`400`) | Ring, bar, badge vàng cam |
| `< 45` (Thấp / Lỗi) | `rose` (`500`/`400`) | Ring, bar, badge đỏ hồng |

### 2.4. Quy tắc Mở rộng Màu Ngữ nghĩa theo Domain (Semantic Domain Colors)

Khi xây app mới có nhiều nhóm dữ liệu hoặc tầng thông tin (ví dụ: trạng thái công việc, danh mục tài chính, tầng ngữ pháp, nhóm nhánh):
- Chọn tối đa **3–4 họ màu phân biệt rõ** trên nền sáng & tối (gợi ý cặp chuẩn đã kiểm chứng: `violet`, `blue`, `orange`, `teal` hoặc `blue`, `indigo`, `amber`, `emerald`).
- **Tập trung vào 1 typed palette map** (ví dụ `CATEGORY_STYLES[key]`) gồm đủ: `softBg`, `text`, `border`, `badge`, `dot`, `ring`, `accentHex` — **tuyệt đối không hardcode rải rác** trong từng component.
- Công thức phối màu dịu cho chip/badge domain:
  - Light: `bg-{color}-50 text-{color}-800 border-{color}-200/80`
  - Dark: `dark:bg-{color}-950/60 dark:text-{color}-200 dark:border-{color}-800`

### 2.5. Typography, Spacing, Radius & Elevation

- **Font duy nhất toàn app:** `"Plus Jakarta Sans", ui-sans-serif, system-ui, -apple-system, sans-serif` — áp dụng qua `--app-font` cho mọi phần tử kể cả `input`, `textarea`, `select`, `button` (chỉ dùng `font-mono` cho block code/JSON/ID kỹ thuật khi cần).
- **Thang chữ chuẩn (Type Scale):**
  - **Brand / Display Hero:** `text-xl sm:text-2xl font-extrabold tracking-tight leading-tight`
  - **Drawer / Primary Title:** `text-lg` hoặc `text-xl font-extrabold tracking-tight leading-tight`
  - **Modal / Card Title:** `text-base font-extrabold tracking-tight leading-tight`
  - **Accordion / Section Title / Desktop Nav:** `text-sm font-bold` (hoặc `font-semibold`)
  - **Nội dung đọc chính (Reading Body):** `text-[13.5px] leading-relaxed` (hoặc `text-sm leading-relaxed` trong `textarea`)
  - **UI Control chuẩn (Nút, Tab, Input, Metadata):** `text-xs font-semibold` (mô tả phụ: `text-xs text-slate-500 dark:text-slate-400`)
  - **Micro Label / Chip / Timestamp:** `text-[11px]` hoặc `text-[10.5px] font-semibold`
  - **Section Uppercase Micro-Header:** `text-xs font-bold uppercase tracking-wide text-slate-500 dark:text-slate-400`
- **Số liệu luôn gắn `tabular-nums`:** Mọi bộ đếm, phần trăm, đồng hồ, tỷ lệ (`3/12`, `85%`, `0:14`, `1.0x`) bắt buộc dùng `tabular-nums` để không giật chiều rộng khi số thay đổi.
- **Chống vỡ layout (Bắt buộc):** Mọi phần tử con trong `flex`/`grid` có chứa văn bản phải có `min-w-0` kết hợp `truncate` (1 dòng) hoặc `break-words` / `line-clamp-2` (nhiều dòng).
- **Thang Bo góc (Radius Scale):**
  - Chip / inline badge / nút siêu nhỏ: `rounded-md`
  - Nút tiêu chuẩn / input phụ / icon button / tab bên trong segmented: `rounded-lg`
  - Input chính / hộp nội dung phụ / segmented container / toast: `rounded-xl`
  - Card chính / Accordion / Modal desktop / Empty state box: `rounded-2xl`
  - Mobile bottom sheet (góc trên): `rounded-t-3xl`
  - App Icon (iOS Squircle): `rounded-[22.5%]`

---

## 3. Kiến trúc Khung App & Điều hướng (App Shell & Navigation)

### 3.1. Root Viewport Shell

Mọi app SPA/PWA đều bọc trong khung cố định chiều cao màn hình thực (`100dvh`, **không dùng `100vh`** để tránh lỗi thanh địa chỉ iOS Safari), chia 2 tầng: vùng nội dung chính (`flex-1 min-h-0`) + thanh điều hướng cố định phía dưới (`shrink-0`).

```tsx
<div className="h-[100dvh] w-screen flex flex-col overflow-hidden bg-slate-50 dark:bg-slate-950 text-slate-900 dark:text-slate-100 pt-safe transition-colors">
  {/* Active View Container — animate nhẹ mỗi lần đổi module */}
  <div key={activeModule} className="flex-1 flex flex-col min-h-0 overflow-hidden app-view-enter">
    {/* Screen Content */}
  </div>

  {/* Unified Bottom Navigation */}
  <nav
    aria-label="Primary navigation"
    className="shrink-0 z-30 bg-white/95 dark:bg-slate-900/95 backdrop-blur-md border-t border-slate-200 dark:border-slate-800 pb-safe"
  >
    ...
  </nav>
</div>
```

### 3.2. Thanh Điều hướng Thống nhất (Unified Responsive Bottom Bar)

- **Mobile (`< md`):** Thanh tab đáy cố định `h-12 pb-safe`, mỗi nút đạt `min-h-[44px]`, icon-only `w-5 h-5`, phản hồi chạm `active:scale-90`, trạng thái active nổi bằng màu thương hiệu (`text-blue-600 dark:text-blue-400` + `stroke-[2.4] scale-105`), có đủ `title`, `aria-label`, `aria-current="page"`.
- **Desktop (`md:` trở lên):** Biến thành Bottom Dock gọn `h-14 max-w-7xl mx-auto px-6`: nhóm module bên trái (nút pill `h-9 px-3.5 rounded-xl text-sm font-semibold`, active đảo màu `bg-slate-900 dark:bg-slate-100 text-white dark:text-slate-900`) và nút `Settings` tách gọn bên phải.
- **Quy tắc chống trùng điều hướng:** Các màn hình con **không** tự vẽ thêm sidebar/navbar trùng chức năng với Bottom Nav chính. Nếu mở màn hình phụ tạm thời (sub-page), dùng **Sub-Header có nút `← Back`** + đường phân cách dọc `h-5 w-px bg-slate-200 dark:bg-slate-700` + tiêu đề.

### 3.3. Code-Splitting & Launch Splash Screen

- **Lazy Views:** Các màn hình không phải trang mở đầu và modal nặng tải bằng `React.lazy` + `<Suspense fallback={<ViewLoadingFallback />}>` (spinner nhỏ `w-5 h-5` giữa nền `bg-slate-50 dark:bg-slate-950`, không nháy trắng).
- **Launch Splash Screen (tùy chọn cho PWA / iOS):**
  - Thời lượng ngắn gọn ~`900ms` + fade-out `300ms` (giảm còn `450ms`/`150ms` nếu `prefers-reduced-motion`).
  - Lưu cờ trong `sessionStorage` để chỉ hiện 1 lần mỗi phiên mở app.
  - Màu nền đồng bộ tuyệt đối với `theme` (`#F8FAFC` Light / `#0F172A` Dark) và khớp cấu hình native SplashScreen (Capacitor) để chuyển cảnh không bị giật.

---

## 4. Năm Khung Bố Cục Trang Chuẩn (5 Universal Screen Blueprints)

Mọi màn hình trong bất kỳ app nào đều có thể dựng từ 1 trong 5 khung chuẩn sau:

### Mẫu 1: Dashboard / Overview (Trang tổng quan & KPI)
Dùng cho: Trang chủ, báo cáo tiến độ, analytics, tổng hợp hoạt động.
- Container cuộn dọc: `max-w-5xl w-full mx-auto px-4 sm:px-6 pt-4 sm:py-6 pb-safe-nav md:pb-8 space-y-4 sm:space-y-5`.
- **Tầng 1 — Hero Summary Card:** Brand/Greeting + Badge nổi bật (vd: streak/status) bên trái + **Circular SVG Gauge** (`84px`) tóm tắt chỉ số chính bên phải.
- **Tầng 2 — KPI Grid (`grid-cols-2 lg:grid-cols-4 gap-3`):** Mỗi thẻ KPI là một `<button>` đi thẳng tới module tương ứng, gồm: Micro-label uppercase + Icon trong ô màu dịu (`w-7 h-7 rounded-lg`) + Số lớn `text-xl font-extrabold tabular-nums` + Sub-metric + Thanh progress `h-1.5`.
- **Tầng 3 — Asymmetric Split (`grid-cols-1 lg:grid-cols-5 gap-3.5`):** 3 cột cho danh sách đối tượng chính kèm progress, 2 cột cho biểu đồ cột 7 ngày (`grid-cols-7 items-end h-32`).
- **Tầng 4 — Recent Activity Feed:** Danh sách mới nhất ngăn bằng `divide-y divide-slate-100 dark:divide-slate-800` kèm nút action nhanh bên phải mỗi dòng.

### Mẫu 2: Management / CRUD List (Trang quản lý dữ liệu)
Dùng cho: Database, thư viện, quản lý tài nguyên, cấu hình nâng cao.
```tsx
<div className="flex-1 overflow-y-auto chunk-scroll bg-slate-50 dark:bg-slate-950">
  <div className="max-w-7xl mx-auto px-4 sm:px-6 pt-4 sm:py-6 pb-safe-nav md:pb-8 space-y-4 sm:space-y-5">
    {/* 1. Top Control Card: Segmented Tabs (trái) + Primary & Secondary Actions (phải) */}
    <section className="p-3 sm:p-3.5 rounded-2xl bg-white dark:bg-slate-900 border border-slate-200 dark:border-slate-800 flex flex-wrap items-center justify-between gap-2.5">
      ...
    </section>

    {/* 2. Content: Single-Focus AccordionCards / Grid Cards */}
    <div key={activeTab} className="space-y-3.5 app-view-enter">
      ...
    </div>
  </div>
</div>
```

### Mẫu 3: Interactive Split Workspace + Side Drawer
Dùng cho: Canvas 2D, danh sách có panel chi tiết bên phải, master-detail, editor.
```tsx
<>
  {/* Sticky 1–2 Row Frosted Header */}
  <header className="bg-white/95 dark:bg-slate-900/95 backdrop-blur-md border-b border-slate-200/80 dark:border-slate-800 shrink-0 z-10">
    {/* Row 1: Primary Tab Selector (auto-center scroll) + Desktop Progress / View Mode Toggle */}
    <div className="max-w-7xl w-full mx-auto px-4 sm:px-6 py-2 flex items-center justify-between gap-2.5">
      ...
    </div>
    {/* Row 2 (tùy chọn): Filter Pills / Tool Toggles (trái) + Search / CTA (phải) */}
    <div className="border-t border-slate-100 dark:border-slate-800/80">
      <div className="max-w-7xl w-full mx-auto px-4 sm:px-6 py-2 flex items-center justify-between gap-2">
        ...
      </div>
    </div>
  </header>

  {/* Split Workspace */}
  <main className="flex-1 flex min-h-0 overflow-hidden relative">
    <div className="flex-1 min-h-0 min-w-0 overflow-hidden relative">
      {/* Main Canvas / Scrollable List */}
    </div>
    {/* Optional Responsive Detail Drawer (Mobile Bottom Sheet -> Tablet Slide -> Desktop Static Panel) */}
  </main>
</>
```

### Mẫu 4: Multi-Column Composer / Builder
Dùng cho: Trình lắp ghép dữ liệu, prompt builder, query builder, form nhiều bước song song.
- **Sticky Header 2 tầng** (chọn nguồn dữ liệu ở Row 1 + thanh filter pill cuộn ngang & nút bật ô search ở Row 2).
- **Expandable Search Bar** mở mượt bằng CSS Grid ngay dưới header khi kích hoạt.
- **Live Output / Preview Card** đặt cố định đầu vùng nội dung: hiển thị kết quả lắp ghép theo mã màu semantic + các ô điền inline co giãn tự động + cụm nút hành động nhanh (`Listen`, `AI`, `Copy`, `Clear`, `Save`).
- **Responsive Columns:** Desktop hiển thị `grid-cols-3` song song để chọn nhanh từng cột; Mobile chuyển thành **3 tab chuyển cột** (`grid-cols-3` segmented) để không phải cuộn quá dài.

### Mẫu 5: Distraction-Free Focus / Card Stage
Dùng cho: Flashcard, onboarding carousel, chế độ xem tập trung/rảnh tay, duyệt từng mục (triage/review).
- Header gọn với chọn tập dữ liệu + thanh tiến độ `n / total`.
- Thân màn hình căn giữa theo chiều dọc (`max-w-3xl mx-auto flex-1 flex flex-col justify-center gap-4`).
- Một thẻ tương tác chính `min-h-[260px] sm:min-h-[300px]` hỗ trợ: **Chạm để lật/mở chi tiết**, **Vuốt trái/phải 60fps để chuyển thẻ**, và **Phím tắt `Space` / `ArrowLeft` / `ArrowRight`**.
- Thanh điều khiển dưới thẻ có nút Prev / Primary Action (Play/Pause) / Next kích thước chạm thoải mái.

---

## 5. Thư viện Component & Interaction Patterns (Copy-Ready)

### 5.1. Thang Kích thước Nút Responsive (iPhone Touch + Desktop Precision)

Nguyên tắc vàng: **Mobile (`< md`) phóng to hơn 1 bậc (36–40px) cho ngón cái; Desktop (`md:`) giữ gọn sắc nét (28–36px).**

| Loại nút | Kích thước & Class chuẩn |
|---|---|
| **Modal Footer / Primary Form CTA** | `h-10 md:h-9 px-4 rounded-lg text-xs font-semibold` (Cancel: `px-3.5`) |
| **Toolbar / Header CTA & Segmented Tab** | `h-9 md:h-8 px-3 rounded-lg text-xs font-semibold` · icon `w-3.5 h-3.5` |
| **Filter Pill / Sub-section CTA** | `h-8 md:h-7 px-3 md:px-2.5 rounded-lg text-xs font-semibold` |
| **Icon Button (Header / Drawer / Card)** | `w-9 h-9 md:w-8 md:h-8 rounded-lg inline-flex items-center justify-center` · icon `w-4 h-4 md:w-3.5 md:h-3.5` |
| **Dense Inline Icon Button (List Row)** | `w-9 h-9 md:w-7 md:h-7 rounded-lg md:rounded-md inline-flex items-center justify-center` |
| **Mobile Bottom Nav Slot** | `min-h-[44px] h-full` trong thanh `h-12 pb-safe` |

> **Bắt buộc:** Mọi `<button>` không phải nút submit phải có `type="button"` và `cursor-pointer`. Mọi nút icon-only phải có `title` và `aria-label`.

### 5.2. Segmented Control & Auto-Centering Horizontal Tabs

**Segmented Control chuẩn:**
```tsx
<div role="tablist" className="inline-flex items-center gap-1 p-1 rounded-xl bg-slate-100 dark:bg-slate-800">
  <button
    type="button"
    role="tab"
    aria-selected={isActive}
    className={`h-9 md:h-8 px-3 rounded-lg text-xs font-semibold transition-colors whitespace-nowrap shrink-0 cursor-pointer ${
      isActive
        ? 'bg-white dark:bg-slate-900 text-slate-900 dark:text-white shadow-xs'
        : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
    }`}
  >
    Label
  </button>
</div>
```
- **2–3 tab cố định trong vùng hẹp (modal/drawer):** dùng `grid grid-cols-2` / `grid-cols-3` để chia đều chiều rộng (trên mobile có thể `grid grid-cols-2 sm:inline-flex w-full sm:w-auto`).
- **Sliding Indicator (cho 2 tab cố định trong drawer):** đặt `<span className="pointer-events-none absolute top-1 bottom-1 left-1 w-[calc(50%-4px)] rounded-lg bg-white dark:bg-slate-900 shadow-xs transition-transform duration-250 ease-[cubic-bezier(0.22,1,0.36,1)]" style={{ transform: isSecond ? 'translate3d(100%,0,0)' : 'translate3d(0,0,0)' }} />`.
- **Auto-Centering Scroll Tab Strip:** Khi danh sách tab cuộn ngang (`overflow-x-auto`), tự động cuộn mượt để tab đang chọn vào giữa khung nhìn:
  ```ts
  const targetLeft =
    activeBtn.offsetWidth >= container.clientWidth
      ? activeBtn.offsetLeft - 4
      : activeBtn.offsetLeft - (container.clientWidth - activeBtn.offsetWidth) / 2;
  const maxScroll = Math.max(0, container.scrollWidth - container.clientWidth);
  container.scrollTo({ left: Math.max(0, Math.min(targetLeft, maxScroll)), behavior: 'smooth' });
  ```

### 5.3. Single-Focus AccordionCard (CSS Grid Height Animation)

Không dùng `max-height` cứng hoặc JS đo chiều cao — dùng CSS Grid `grid-rows-[1fr]` / `grid-rows-[0fr]` mượt mà với mọi độ dài nội dung:

```tsx
<section
  className={`rounded-2xl bg-white dark:bg-slate-900 border transition-[border-color,box-shadow] duration-300 ease-[cubic-bezier(0.22,1,0.36,1)] overflow-hidden ${
    isOpen
      ? 'border-slate-300 dark:border-slate-700 shadow-sm'
      : 'border-slate-200 dark:border-slate-800 shadow-none'
  }`}
>
  {/* Header: Title button (flex-1 min-w-0) + Optional Actions (stopPropagation) + ChevronDown (-rotate-90 / rotate-0) */}
  <div
    aria-hidden={!isOpen}
    className={`grid transition-[grid-template-rows,opacity] duration-300 ease-[cubic-bezier(0.22,1,0.36,1)] ${
      isOpen ? 'grid-rows-[1fr] opacity-100' : 'grid-rows-[0fr] opacity-0 pointer-events-none'
    }`}
  >
    <div className="overflow-hidden">
      <div
        className={`px-4 sm:px-5 pb-4 pt-3.5 border-t border-slate-100 dark:border-slate-800 transition-transform duration-300 ease-[cubic-bezier(0.22,1,0.36,1)] ${
          isOpen ? 'translate-y-0' : '-translate-y-1.5'
        }`}
      >
        {children}
      </div>
    </div>
  </div>
</section>
```
- Pattern CSS Grid này cũng dùng cho **Expandable Search Bar** ẩn/hiện mượt mà không giật layout.

### 5.4. SheetModal & Responsive Side Drawer

Cả hai đều sử dụng chung hook gesture `useIosSheetMotion` (xem Mục 6.2):

- **SheetModal (`variant: 'modal'` — Form, Settings, Import, Confirm):**
  - Wrapper: `fixed inset-0 z-50 flex items-end md:items-center justify-center md:p-4`.
  - Mobile: neo đáy `rounded-t-3xl pb-safe max-h-[90dvh]`, có thanh drag handle (`data-sheet-handle="true"`, thanh `w-10 h-1.5 rounded-full bg-slate-300 dark:bg-slate-700`).
  - Desktop: căn giữa `md:rounded-2xl md:max-w-md` (hoặc `md:max-w-lg` / `md:max-w-2xl` cho form lớn).
  - Bố cục 3 tầng cố định: Header (`shrink-0`, `data-sheet-handle="true"`) -> Body cuộn độc lập (`flex-1 overflow-y-auto chunk-scroll p-5 space-y-4`) -> Footer (`shrink-0 border-t border-slate-100 dark:border-slate-800 flex items-center justify-end gap-2`).
- **Responsive Side Drawer (`variant: 'drawer'` — Chi tiết mục, Luyện tập, Inspector):**
  - Mobile (`< md`): Bottom sheet `fixed inset-x-0 bottom-0 max-h-[88dvh] rounded-t-3xl pb-safe z-50` + backdrop (`lg:hidden`).
  - Tablet (`md` -> `lg`): Overlay trượt từ phải `md:inset-y-0 md:left-auto md:right-0 md:max-h-none md:rounded-none md:max-w-[480px]`.
  - Desktop (`lg:`): Đứng tĩnh song song trong split workspace `lg:static lg:w-[456px] xl:w-[480px] lg:shadow-none border-l`.
  - Header drawer có thể tích hợp điều hướng `Prev / Next` (`ChevronLeft` / `ChevronRight`) để người dùng duyệt liên tục mà không phải đóng/mở drawer.

### 5.5. In-Modal Sub-View & Inline Confirmation (Chống xếp chồng Modal)

- **In-Modal Drill-Down:** Trong modal cài đặt hoặc chi tiết, khi có màn hình phụ (vd: chọn giọng đọc, xem lịch sử log), đổi `view` state ngay trong cùng modal, thay header bằng nút `<` Back + tiêu đề mới, gắn `key={view}` + `app-flip-reveal`.
- **Inline Confirmation (Xóa / Ghi đè dữ liệu):**
  - Trong form modal: bấm `Delete` -> chuyển thành cụm inline `Delete? [Confirm] [Cancel]` ngay trong footer.
  - Trong card thao tác nguy hiểm (vd: Restore backup): hiện hộp xác nhận inline (`bg-slate-50 dark:bg-slate-800/60 border rounded-xl p-3.5 app-flip-reveal`) tóm tắt tác động + `Cancel` / `Confirm`.
  - Tuyệt đối không dùng `window.confirm()` / `window.alert()`.

### 5.6. High-Density Picker (Chọn nhanh trong danh sách 15–100+ mục)

Khi đặt bộ chọn lớn trong drawer hoặc form hẹp:
- Bọc trong khung gọn: `rounded-xl border border-slate-200/90 dark:border-slate-800 bg-slate-50/70 dark:bg-slate-900/60 p-2 space-y-2`.
- Thanh công cụ 1 dòng: **Category Tabs kèm số lượng (`tabular-nums`)** bên trái + 2 nút icon bên phải: **Toggle chế độ Chip / List (hiện mô tả chi tiết cho mobile)** + **Toggle Search**.
- Search luôn **tìm xuyên nhóm** và **không phân biệt dấu** (`NFD` strip diacritics + `đ -> d`).
- Khung cuộn giới hạn chiều cao: `max-h-[144px] overflow-y-auto chunk-scroll`.

### 5.7. Form Controls & Auto-Sizing Inline Inputs

- **Input / Select / Textarea chuẩn:**
  `w-full min-w-0 h-10 md:h-9 px-3 rounded-xl` (hoặc `rounded-lg` cho input phụ) + `border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-950 text-xs text-slate-900 dark:text-slate-100 placeholder:text-slate-400 focus:outline-none focus:ring-2 focus:ring-blue-500/30`.
- **Select mũi tên tùy chỉnh:** dùng `appearance-none pl-3 pr-8` + `<ChevronDown className="pointer-events-none absolute right-2.5 w-3.5 h-3.5 text-slate-400" />`.
- **Auto-Sizing Inline Input (ô nhập co giãn đúng độ dài chữ đang gõ):** Dùng kỹ thuật CSS Grid mirror span (zero JS measurement):
  ```tsx
  <span className="inline-grid items-center max-w-full align-middle">
    <span aria-hidden="true" className="col-start-1 row-start-1 invisible whitespace-pre px-2 py-1 text-sm font-medium">
      {value || placeholder}
    </span>
    <input
      value={value}
      onChange={onChange}
      placeholder={placeholder}
      className="col-start-1 row-start-1 w-full min-w-0 px-2 py-1 rounded-md border text-sm font-medium"
    />
  </span>
  ```
- **Accessible Interactive Card:** Khi card lớn có chứa nút con (vd: nút phát âm, nút xóa), thẻ ngoài dùng `role="button" tabIndex={0}` + `onKeyDown` (`Enter`/`Space`) + `focus-visible:ring-2 focus-visible:ring-blue-500/40`; các nút con bắt buộc gọi `e.stopPropagation()`.

### 5.8. Data Visualization & AI Async Widget Pattern

- **Progress Bar:** Mảnh, tinh tế `h-1.5 rounded-full bg-slate-200 dark:bg-slate-800 overflow-hidden` với thanh chạy `bg-emerald-600 dark:bg-emerald-500 transition-all duration-300`. Có thể xếp nhiều đoạn (`flex`) để biểu diễn nhiều trạng thái (vd: `Mastered` xanh lá + `Familiar` vàng).
- **Circular SVG Ring Gauge:** Dùng `<svg className="-rotate-90">` với 2 `<circle>`, `strokeLinecap="round"`, `strokeDasharray={C}`, `strokeDashoffset={C * (1 - pct / 100)}`, `transition-[stroke-dashoffset] duration-500 ease-out` và đặt số `tabular-nums` ở giữa.
- **AI / Async Action Widget (4-Phase State Machine):**
  1. `idle`: Nhãn gọn + Primary CTA (`Run`/`Speak`) + nút xem lại kết quả trước (nếu có).
  2. `active` (vd: đang ghi âm / streaming): Chỉ báo chấm `animate-pulse` + bộ đếm thời gian `tabular-nums` + visualizer trực tiếp + nút `Cancel` (`X`) và nút hoàn tất (`rose-600`).
  3. `processing`: `<Loader2 className="w-4 h-4 animate-spin" />` + thông điệp ngắn đang xử lý.
  4. `result` / `error`: Hiện kết quả bằng `app-flip-reveal` (tổng điểm + breakdown chi tiết + gợi ý cải thiện). Nếu lỗi cấu hình (vd: thiếu API key), hiển thị **Actionable Error Banner** có sẵn nút đi thẳng tới `Open Settings`.

### 5.9. Feedback States: Loading, Empty, Error & Toast

- **Full-Screen Loading:** Căn giữa màn hình `h-[100dvh] pt-safe pb-safe`, `<Loader2 className="w-6 h-6 animate-spin" />` + 1 dòng ngắn.
- **Recoverable Error Card:** `max-w-md rounded-2xl bg-white dark:bg-slate-900 border p-6 text-center space-y-4` + icon `AlertCircle` trong khung `bg-rose-50 dark:bg-rose-950/60` + nút `Retry` (`min-h-[44px]`).
- **Empty State:** Khung viền đứt nhẹ `py-6 px-4 rounded-xl border border-dashed border-slate-200 dark:border-slate-800 text-center` + 1 dòng ngắn + nút CTA tạo/import ngay tại chỗ.
- **Toast Notification:** Cố định giữa đáy `fixed bottom-20 left-1/2 -translate-x-1/2 z-50 max-w-[92vw]` (luôn cao hơn Bottom Nav mobile), dùng `app-toast-enter`, nền `bg-slate-900 dark:bg-slate-800 border border-slate-700/60` (hoặc `bg-rose-700` khi lỗi), tự ẩn sau `4000ms`, hỗ trợ nút **`Undo`** màu `text-amber-300 underline font-bold` cho thao tác xóa.

---

## 6. Hệ thống Motion, Gesture & Scrollbar

### 6.1. CSS Motion & Scrollbar Core (`src/index.css`)

Mọi app mới copy nguyên bộ token chuyển động và scrollbar sau (chỉ dùng `transform` + `opacity`, 100% GPU-composited, có sẵn kill-switch cho `prefers-reduced-motion`):

```css
:root {
  --ease-spring: cubic-bezier(0.22, 1, 0.36, 1);
  --ease-ios-sheet: cubic-bezier(0.32, 0.72, 0, 1);
}
```

| Utility Class | Hành vi & Ứng dụng |
|---|---|
| `app-view-enter` | Vào màn hình / chuyển tab chính (`opacity 0->1`, `translateY 8px->0`, `240ms --ease-spring`) |
| `app-backdrop-enter` / `exit` | Hiện/ẩn nền mờ (`260ms` / `220ms`) |
| `ios-sheet-enter` / `exit` | Modal: mobile trượt từ đáy (`340ms`/`240ms --ease-ios-sheet`); `md:` pop-in/out (`scale 0.96`, `240ms`/`190ms`) |
| `app-drawer-enter` / `exit` | Drawer: mobile trượt từ đáy; `md:` trượt từ phải (`300ms`/`220ms`); `lg:` fade + trượt 20px (`240ms`/`180ms`) |
| `app-flip-reveal` | Lật thẻ, đổi sub-view trong modal, hiện thẻ kết quả/confirm (`scale 0.985 + translateY 4px`, `220ms`) |
| `app-toast-enter` | Toast pop-in từ dưới (`translateY 12px + scale 0.96`, `240ms`) |
| `chunk-scroll` | Thanh cuộn mảnh `6px` bo tròn `9999px`, track trong suốt, đổi màu tự động ở dark mode + `-webkit-overflow-scrolling: touch` |
| `no-scrollbar` | Ẩn thanh cuộn cho dải filter pill cuộn ngang |
| `mindmap-dot-grid` | Nền chấm bi `24px` cho canvas 2D (Light `#f8fafc`, Dark `#0b1120`) |

```css
@media (prefers-reduced-motion: reduce) {
  *, *::before, *::after {
    animation-duration: 0.01ms !important;
    animation-iteration-count: 1 !important;
    transition-duration: 0.01ms !important;
  }
}
```

### 6.2. Kiến trúc Gesture iOS Bottom Sheet (`useIosSheetMotion`)

Khi xây modal hoặc drawer trên mobile, cài đặt đủ 7 cơ chế để đạt cảm giác native iOS:
1. **LIFO Escape Stack toàn cục:** Phím `Escape` luôn chỉ đóng sheet/modal nằm trên cùng (module-level stack), không đóng nhầm lớp bên dưới.
2. **Pull-down-to-dismiss chỉ ở mobile (`max-width: 767px`):** Lắng nghe `touchmove` với `{ passive: false }` để gọi `e.preventDefault()` khi đã khóa hướng kéo xuống.
3. **Scroll-top aware:** Chỉ cho phép kéo đóng từ thân sheet nếu mọi vùng cuộn bên trong đều đang ở đỉnh (`scrollTop <= 1`); nếu người dùng kéo từ vùng gắn `data-sheet-handle="true"` thì luôn cho kéo.
4. **Gesture exclusion:** Không cướp cử chỉ của `TEXTAREA`, `SELECT`, `INPUT[range|text|search]` hoặc phần tử gắn `data-sheet-no-drag="true"`.
5. **Clamp & Backdrop Scrubbing:** Kẹp `dy >= 0` (đáy sheet không bị hở khỏi mép dưới màn hình) và giảm dần `backdrop.style.opacity` theo tỷ lệ `dy / sheetHeight`.
6. **Distance + Velocity Threshold:** Đóng nếu kéo vượt `min(130px, 28% height)` HOẶC vẩy nhanh (`velocityY >= 0.48 px/ms` và `dy >= 24px`); ngược lại bật lò xo về `0` với `--ease-ios-sheet`.
7. **Click Suppression:** Chặn click nhầm trong `260ms` sau khi kết thúc thao tác kéo (`click` capture listener).

### 6.3. Gesture Vuốt Thẻ & Canvas 2D

- **Swipe Card 60fps:** Khóa trục ngang/dọc sau 6px di chuyển (`|dx| > |dy| * 1.1`), áp dụng lực cản nhẹ (damping) + xoay nhỏ tối đa `±5deg`, cập nhật trực tiếp `el.style.transform` qua `ref` (không `setState` trong `touchmove`). Đủ ngưỡng (`±56px` hoặc `|v| >= 0.35`) thì bay ra rồi trượt thẻ mới vào.
- **2D Interactive Canvas:**
  - Dùng `transform: translate(x, y) scale(s)` (2D) thay vì `translate3d` trên container lớn để tránh lỗi GPU tile eviction trên iOS WebKit.
  - Cung cấp **Dual View** trên mobile khi canvas phức tạp: người dùng chuyển dễ dàng giữa `2D Canvas` và `Cards` (accordion danh sách).
  - Đặt cụm điều khiển nổi cố định góc dưới-trái (`bottom-4 left-4 z-20 backdrop-blur-sm rounded-xl border shadow-sm`): `−`, `100%` (`tabular-nums`), `+`, `Fit`, và chỉ hiện nút `Reset` / `Expand` khi người dùng thực sự đã thay đổi vị trí hoặc thu gọn nhánh.

---

## 7. Mobile, PWA & iOS / Capacitor Readiness

1. **`index.html` chuẩn mobile-first:**
   - Viewport: `width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no, viewport-fit=cover`.
   - PWA/iOS meta: `apple-mobile-web-app-capable="yes"`, `apple-mobile-web-app-status-bar-style="black-translucent"`, `theme-color`.
   - Body: `overscroll-behavior-y: none`, `-webkit-tap-highlight-color: transparent`, `-webkit-font-smoothing: antialiased`.
2. **Safe Area Utilities (Notch / Dynamic Island / Home Indicator):**
   - `.pt-safe { padding-top: env(safe-area-inset-top, 0px); }`
   - `.pb-safe { padding-bottom: env(safe-area-inset-bottom, 0px); }`
   - `.pb-safe-nav { padding-bottom: 1.5rem; }` (dùng cho đáy vùng cuộn để không dính sát Bottom Nav).
   - Với Capacitor iOS: cấu hình `ios: { contentInset: 'never' }` để CSS `env(safe-area-inset-*)` làm chủ toàn bộ khoảng đệm, không bị double padding.
3. **Phần cứng & Trình duyệt di động:**
   - **Audio / TTS trên iOS:** Luôn gọi hàm mở khóa audio trong trực tiếp user gesture (`onClick`) trước khi phát chuỗi tự động.
   - **Screen Wake Lock:** Với chế độ rảnh tay / chạy tự động, gọi `navigator.wakeLock.request('screen')` và tự xin lại khi `document.visibilityState === 'visible'`; giải phóng khi dừng hoặc unmount.
   - **Export / Share đa nền tảng:** Hỗ trợ fallback linh hoạt: Web Share API (trên iOS/mobile) -> Download file (trên desktop) -> Copy JSON vào clipboard (luôn có phản hồi Toast/icon `Check` 1.8s).

---

## 8. Accessibility, Keyboard & Pre-Ship Checklist

### 8.1. Quy tắc Phím tắt & ARIA chuẩn

- **Phím tắt toàn cục:** Luôn bỏ qua khi focus đang nằm trong `INPUT`, `TEXTAREA`, `SELECT`.
- **Phím tắt form:** Hỗ trợ `Cmd/Ctrl + Enter` để submit nhanh trong `<textarea>`, `Enter` để submit input một dòng.
- **ARIA bắt buộc:**
  - Modal: `role="dialog" aria-modal="true" aria-label / aria-labelledby`
  - Tabs: `role="tablist"` + `role="tab" aria-selected={...}`
  - Toggle switch: `role="switch" aria-checked={...}`
  - Progress bar: `role="progressbar" aria-valuenow={...} aria-valuemin={0} aria-valuemax={100} aria-label="..."`
  - Accordion header: `aria-expanded={isOpen}`, body ẩn: `aria-hidden={!isOpen}`
  - Toast / Splash: `role="status"`

### 8.2. Pre-Ship QA Checklist (Dùng trước khi hoàn thành bất kỳ màn hình nào)

- [ ] **Layout Blueprint:** Tuân thủ đúng 1 trong 5 mẫu bố cục chuẩn; không tạo thanh nav trùng với Bottom Nav chính; dùng `100dvh` và `pt-safe` / `pb-safe` / `pb-safe-nav`.
- [ ] **100% Dark Mode Parity:** Soát kỹ mọi `bg-*`, `text-*`, `border-*`, `hover:*`, `disabled:*` — đặc biệt là `<textarea>`, modal footer, banner lỗi và `<pre>`.
- [ ] **Zero Horizontal Overflow:** Mọi flex/grid chứa chữ dài đều có `min-w-0` + `truncate`/`break-words`; các vùng cuộn gắn `chunk-scroll` (hoặc `no-scrollbar` cho pill bar).
- [ ] **Microcopy Tối giản:** Nhãn nút/tab ngắn 1–2 từ, không câu hướng dẫn thừa, không lặp chữ cạnh icon đã rõ nghĩa.
- [ ] **Touch & Button Sizing:** Nút mobile đủ lớn (`36–44px`), desktop gọn (`28–36px`), mọi `<button>` có `type="button"` (trừ submit) và `cursor-pointer`, nút icon-only có `title` + `aria-label`.
- [ ] **Modal & Drawer Polish:** Dùng `useIosSheetMotion` (kéo xuống để đóng trên mobile, LIFO `Escape`, click backdrop để đóng), không xếp chồng modal lên modal, không dùng `window.confirm`.
- [ ] **Numbers & Semantics:** Mọi số liệu/đếm/phần trăm dùng `tabular-nums`; màu domain lấy từ palette map tập trung; điểm số dùng đúng thang `emerald / blue / amber / rose`.
- [ ] **Complete States:** Đủ Loading, Empty (viền đứt + CTA), Error (kèm hướng khắc phục), Success Toast (né Bottom Nav `bottom-20`), và Undo khi xóa dữ liệu lớn.
- [ ] **375px Mobile Check:** Kiểm tra không vỡ hàng, không che khuất bởi Bottom Nav, không phụ thuộc `hover:` để xem thông tin quan trọng.
