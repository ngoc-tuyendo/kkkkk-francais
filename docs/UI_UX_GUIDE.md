# Universal UI/UX Design System & Engineering Guide

> **Tài liệu chuẩn hóa hệ thống thiết kế UI/UX dùng chung cho mọi ứng dụng** (Web, PWA, Electron, Capacitor và Native SwiftUI iOS / macOS).
>
> **Phạm vi áp dụng:** Thiết kế **100% độc lập với domain (app-agnostic)** — copy trực tiếp làm chuẩn thiết kế cho bất kỳ sản phẩm nào (SaaS, công cụ làm việc, quản lý dữ liệu, app học tập, AI tool, dashboard cá nhân...) để mọi app trong hệ sinh thái đều có cảm giác **gọn gàng, mượt mà, đồng bộ và chuẩn native**.
>
> **Cách dùng cho Developer & AI Agent:** Khi khởi tạo project mới hoặc xây dựng màn hình/component mới, tuân thủ chính xác triết lý, bảng token (Hex + Tailwind + SwiftUI), khung bố cục, cử chỉ, trạng thái phản hồi và checklist bên dưới.

---

## 1. Triết lý thiết kế (7 Core Principles)

1. **Calm, Flat & High-Density (Gọn, phẳng, mật độ thông tin cao):**
   - Hỗ trợ 2 chế độ nền đồng nhất:
     - **Solid Neutral Canvas:** Nền trang trung tính rất nhạt (`#F8FAFC` / `#020617`), khối nội dung nổi bằng nền tương phản (`#FFFFFF` / `#0F172A`) + viền mảnh `1px` (`#E2E8F0` / `#1E293B`).
     - **Ambient Wallpaper + Translucent Glass (tùy chọn):** Ảnh nền phủ lớp veil adaptive (`#F8FAFC` 36% Light / `#020617` 56% Dark) kết hợp card/bar bán trong suốt (`80–86%` opacity) + viền mảnh `1px` để vừa có chiều sâu vừa đảm bảo độ tương phản đọc tuyệt đối.
   - Hạn chế đổ bóng: chỉ dùng bóng rất nhẹ cho tab đang chọn, card accordion đang mở, thanh nổi/FAB và modal/toast overlay.
2. **Ultra-Short Microcopy (Tối giản chữ tối đa):**
   - Nhãn nút, tab, tiêu đề ngắn gọn **1–2 từ**: `Save`, `Cancel`, `Add`, `Edit`, `Delete`, `Import`, `Export`, `Copy`, `Retry`, `Reset`, `Fit`, `Back`, `Done`, `Confirm`.
   - Không viết câu giải thích dài dòng trên nút, không hiện gợi ý phím tắt thừa trên UI, không lặp chữ cạnh icon đã tự giải nghĩa (`X`, kính lúp, loa, cài đặt, quay lại) — chỉ cần `title` + `aria-label` (Web) hoặc `.accessibilityLabel` + `.help` (SwiftUI).
3. **Dual-Theme First (Light + Dark đồng bộ 100%):**
   - Mọi bề mặt, chữ, viền, input, hover, divider, badge, veil và scrollbar đều **bắt buộc** khai báo cặp Light + Dark đồng bộ (`dark:*` trong Tailwind v4 hoặc `Color.adaptive(light:dark:)` trong SwiftUI).
   - Không bao giờ để sót phần tử chỉ có màu Light (đặc biệt ở footer modal, `<textarea>`, banner lỗi, sheet/popover).
4. **Mobile-First & Adaptive Desktop/Native Feel:**
   - Chạy mượt từ `375px` (iPhone) đến màn hình lớn (`max-w-7xl` / `960–1120pt`).
   - Web dùng `100dvh` + safe area (`pt-safe`, `pb-safe`, `pb-safe-nav`); Native dùng `safeAreaInsets` + adaptive layout theo breakpoint (`>= 580px` / `md:`).
   - **Không phụ thuộc `hover:`:** Mọi thông tin và thao tác quan trọng phải truy cập trực tiếp bằng chạm trên mobile.
5. **Single-Focus Progressive Disclosure (Tiết lộ thông tin theo ngữ cảnh):**
   - Danh sách nhiều tầng dùng **Accordion mở từng mục một** (mở mục mới tự đóng mục cũ).
   - Không xếp chồng nhiều modal: dùng **In-Modal Sub-View** (nút `< Back` trượt trong cùng modal) và **Inline Confirmation** ngay tại chỗ thay cho `window.confirm()` / system alert.
   - Ô tìm kiếm phụ ẩn sau nút icon kính lúp, mở mượt khi cần.
6. **Direct Manipulation & 60fps Native Motion:**
   - Chỉ animate `transform` & `opacity` (Web) hoặc spring nhẹ (SwiftUI), tôn trọng tuyệt đối `prefers-reduced-motion` / `accessibilityReduceMotion`.
   - Hỗ trợ đầy đủ cử chỉ tự nhiên: kéo xuống để đóng bottom sheet, vuốt mép trái để quay lại (kể cả khi ẩn navbar hệ thống), vuốt thẻ 60fps, kéo-thả nút nổi hít cạnh, chọn trực tiếp văn bản để kích hoạt hành động nhanh.
7. **Resilient, Offline-First & Media-Aware UX:**
   - Luôn có đủ 5 trạng thái: **Loading**, **Empty**, **Error (kèm Retry / Open Settings)**, **Success Toast**, và **Undo** cho thao tác xóa/reset dữ liệu quan trọng.
   - Các tính năng AI/Cloud/Audio phải có chế độ fallback offline mượt mà, hiển thị rõ trạng thái cache/quota và đảm bảo **độc quyền âm thanh** (không phát chồng nhiều nguồn âm thanh).

---

## 2. Nền tảng Hệ thống (Design Tokens)

> **Quy tắc đồng bộ đa nền tảng:** Mọi app (Web lẫn Native) dùng chung chính xác bộ mã Hex, tỷ lệ alpha, thang chữ, thang bo góc và đường cong chuyển động bên dưới.

### 2.1. Bảng màu Trung tính (Neutral Surfaces, Borders & Text)

| Vai trò | Light (Hex / Alpha) | Dark (Hex / Alpha) | Tailwind v4 | SwiftUI (`AppTheme.*`) |
|---|---|---|---|---|
| Nền trang chính (opaque) | `#F8FAFC` | `#020617` | `bg-slate-50 dark:bg-slate-950` | `pageBg` |
| Nền card / modal (opaque / glass) | `#FFFFFF` (1.0 / 0.84) | `#0F172A` (1.0 / 0.80) | `bg-white dark:bg-slate-900` | `cardBg` |
| Header / Bottom Bar / Mini-Player | `#FFFFFF` (0.86–0.95) | `#0F172A` (0.84–0.95) | `bg-white/95 dark:bg-slate-900/95 backdrop-blur-md` | `barBg` |
| Nền phụ / track tab / nút icon phụ | `#F1F5F9` (0.84–1.0) | `#1E293B` (0.78–1.0) | `bg-slate-100 dark:bg-slate-800` | `subtleBg` |
| Nền hộp lồng bên trong card | `#F8FAFC` (0.76–0.80) | `#1E293B` (0.45–0.52) | `bg-slate-50/80 dark:bg-slate-800/45` | `nestedBg` |
| Nền input / textarea / select | `#FFFFFF` (0.90–1.0) | `#020617` (0.84–1.0) | `bg-white dark:bg-slate-950` | `inputBg` |
| Backdrop phủ nền modal | `#020617` (0.50) | `#020617` (0.50) | `bg-slate-950/50 backdrop-blur-xs` | `backdrop` |
| Veil phủ trên ảnh nền (nếu dùng) | `#F8FAFC` (0.36) | `#020617` (0.56) | `bg-slate-50/36 dark:bg-slate-950/56` | `AppBackgroundView` |
| Viền mặc định (`1px`) | `#E2E8F0` | `#1E293B` | `border-slate-200 dark:border-slate-800` | `border` |
| Viền input / nút outline / dashed | `#E2E8F0` | `#334155` | `border-slate-200 dark:border-slate-700` | `inputBorder` |
| Đường phân tách nội bộ (`1px`) | `#F1F5F9` | `#1E293B` | `border-slate-100 dark:border-slate-800` | `divider` |
| Viền card đang mở / drag handle | `#CBD5E1` | `#334155` | `border-slate-300 dark:border-slate-700` | `activeBorder` |
| Chữ tiêu đề chính (Level 1) | `#0F172A` | `#F8FAFC` | `text-slate-900 dark:text-slate-50` | `textPrimary` |
| Chữ nội dung đọc (Level 2) | `#334155` | `#E2E8F0` | `text-slate-700 dark:text-slate-200` | `textBody` |
| Chữ phụ / metadata (Level 3) | `#64748B` | `#94A3B8` | `text-slate-500 dark:text-slate-400` | `textMuted` |
| Chữ nhạt / placeholder (Level 4) | `#94A3B8` | `#64748B` | `text-slate-400 dark:text-slate-500` | `textSubtle` |

### 2.2. Màu Hành động & Trạng thái (Action & Status Tokens)

| Vai trò | Light / Dark Hex | Tailwind v4 | SwiftUI (`AppTheme.*`) |
|---|---|---|---|
| **Primary CTA** (`Save`, `Add`, `Done`, `Confirm`) | `#0F172A` / `#2563EB` · text `#FFF` | `bg-slate-900 dark:bg-blue-600 hover:bg-slate-800 dark:hover:bg-blue-500 text-white` | `primaryCtaBg` / `primaryCtaText` |
| **Disabled CTA** | `#E2E8F0` / `#334155` · text `#94A3B8` / `#64748B` | `disabled:bg-slate-200 dark:disabled:bg-slate-700 disabled:text-slate-400` | `disabledBg` / `disabledText` |
| **Secondary / Outline Button** | `cardBg` + `inputBorder` + `textBody` | `bg-white dark:bg-slate-900 border border-slate-200 dark:border-slate-700 text-slate-700 dark:text-slate-200` | `OutlineButton` |
| **Active Pill / Desktop Active Tab** | `#0F172A` (`#FFF`) / `#F1F5F9` (`#0F172A`) | `bg-slate-900 dark:bg-slate-100 text-white dark:text-slate-900` | `activePillBg` / `activePillText` |
| **Accent / Active Icon / Link** | `#2563EB` / `#60A5FA` | `text-blue-600 dark:text-blue-400` | `accent` |
| **Selected Item Highlight** | `#EFF6FF` (0.7) / `#172554` (0.45) · border `#60A5FA` / `#3B82F6` | `bg-blue-50/70 dark:bg-blue-950/45 border-blue-400 dark:border-blue-500` | `selectedBg` / `selectedBorder` |
| **Success / Completed / Mastered** | `#059669` / `#10B981` | `bg-emerald-600 dark:bg-emerald-500` | `success` |
| **Warning / In-Progress / Familiar** | `#D97706` / `#F59E0B` | `bg-amber-600 dark:bg-amber-500` | `warning` |
| **Danger / Error / Due Badge** | `#E11D48` / `#F43F5E` | `bg-rose-600 dark:bg-rose-500` | `danger` |
| **Toast (Normal / Error / Undo)** | `#0F172A` (`#1E293B`) / `#BE123C` / Undo `#FCD34D` | `bg-slate-900 dark:bg-slate-800` · `bg-rose-700` · `text-amber-300` | `toastBg` / `toastErrorBg` / `toastUndo` |

### 2.3. Thang màu Điểm số / Ngưỡng chất lượng (Score Threshold Palette)

Dùng thống nhất cho mọi Circular Gauge, thanh điểm, readiness score, health score hoặc đánh giá AI:

| Ngưỡng (`%`) | Họ màu | Ứng dụng |
|---|---|---|
| `>= 80` (Tốt / Đạt chuẩn) | `emerald` (`#059669` / `#10B981`) | Ring, bar, badge xanh lá |
| `65 – 79` (Khá / Ổn định) | `blue` (`#2563EB` / `#3B82F6`) | Ring, bar, badge xanh dương |
| `45 – 64` (Cần chú ý) | `amber` (`#D97706` / `#F59E0B`) | Ring, bar, badge vàng cam |
| `< 45` (Thấp / Lỗi) | `rose` (`#E11D48` / `#F43F5E`) | Ring, bar, badge đỏ hồng |

### 2.4. Bảng màu Ngữ nghĩa Tập trung (Centralized Domain Palette)

Khi app có nhiều nhóm/cấp độ/danh mục dữ liệu (vd: trạng thái công việc, cấp độ, module, nhánh tài chính):
- **Tập trung vào 1 typed palette map duy nhất** (vd: `DomainPalette` / `CATEGORY_STYLES[key]`) gồm đủ 5 thuộc tính: `softBg`, `text`, `border`, `solid`, `dot` — **tuyệt đối không hardcode màu rải rác** trong từng component.
- **8 họ màu đã kiểm chứng độ tương phản Light + Dark:** `blue`, `violet`, `orange`, `teal`, `indigo`, `emerald`, `amber`, `rose`.
  - Gợi ý xoay vòng cho danh mục tuần tự (modules/groups): `blue → violet → orange → teal → indigo`.
  - Gợi ý cho 4 cấp độ/tier tiến trình: `blue → teal → amber → rose`.
  - Gợi ý cho điểm thưởng / streak / highlight nổi bật: `orange`.
- Công thức phối màu dịu cho chip/badge:
  - Light: `bg-{color}-50 text-{color}-800 border-{color}-200/85`
  - Dark: `dark:bg-{color}-950/55 dark:text-{color}-200 dark:border-{color}-800/75`

### 2.5. Typography, Radius & Motion Scale

- **Font:** Web ưu tiên `"Plus Jakarta Sans", ui-sans-serif, system-ui, -apple-system, sans-serif` (áp dụng cả cho `input`, `textarea`, `select`, `button`); Native iOS/macOS dùng SF Pro (`Font.system(..., design: .default)`); chỉ dùng monospace cho code/JSON/ID kỹ thuật.
- **Thang chữ chuẩn (Type Scale):**
  - **Hero / Display:** `22px` (`text-xl sm:text-2xl font-extrabold`) — tiêu đề banner chính
  - **Page / Drawer Title:** `18px` (`text-lg font-extrabold`) — tiêu đề trong `FrostedHeaderBar`
  - **Card / Modal / Sub-Header Title:** `15–16px` (`text-base font-bold`)
  - **Section / Accordion / Desktop Nav:** `14px` (`text-sm font-bold`)
  - **Reading Body / Input:** `13.5px` (`text-[13.5px] leading-relaxed`, regular / medium)
  - **UI Control (Button, Tab, Pill, Toast):** `12px` (`text-xs font-semibold`)
  - **Caption / Secondary Text:** `12px` (`text-xs`, `textMuted`)
  - **Micro Label / Chip / Timestamp:** `11px` (`text-[11px] font-semibold`)
  - **Uppercase Section Micro-Header:** `11px` (`text-[11px] font-bold uppercase tracking-wide`, `textMuted`)
- **Chống nhảy chiều rộng số (Bắt buộc):** Mọi bộ đếm, phần trăm, đồng hồ, XP, tỷ lệ (`3/12`, `85%`, `0:14`, `1.0x`) luôn gắn `tabular-nums` (Web) / `.monospacedDigit()` (SwiftUI).
- **Chống tràn chữ (Bắt buộc):** Mọi phần tử text trong flex/HStack phải giới hạn đúng (`min-w-0` + `truncate` / `line-clamp-2` trên Web; `.lineLimit(1)` + `.frame(maxWidth: .infinity, alignment: .leading)` trên SwiftUI).
- **Thang Bo góc (Radius Scale — dùng continuous corners trên Apple platforms):**
  - `xs = 6px` (`rounded-md`): chip, inline badge, nút siêu nhỏ
  - `sm = 8px` (`rounded-lg`): nút tiêu chuẩn, icon button, tab bên trong segmented, filter pill, phím trợ nhập
  - `md = 12px` (`rounded-xl`): input chính, hộp `nestedBg`, track segmented, toast
  - `lg = 16px` (`rounded-2xl`): card chính, accordion, modal desktop, empty/error box
  - `sheet = 24px` (`rounded-t-3xl`): mobile bottom sheet
  - App Icon (iOS Squircle): `22.5%` kích thước cạnh
- **Đường cong Chuyển động Chuẩn:**
  - **Spring chính:** Web `cubic-bezier(0.22, 1, 0.36, 1)` (`240–300ms`) · SwiftUI `.spring(response: 0.30, dampingFraction: 0.86)`
  - **Sheet:** Web `cubic-bezier(0.32, 0.72, 0, 1)` (`340ms` in / `240ms` out) · SwiftUI `.spring(response: 0.34, dampingFraction: 0.88)`
  - **Quick transition:** `ease-out 200ms` (đổi tab chính, dismiss toast, đổi trạng thái nhẹ)
  - **Flip / Reveal:** `220–260ms` (lật thẻ, đổi sub-view trong modal, hiện inline confirmation)

---

## 3. Kiến trúc Khung App, Điều hướng & Lớp phủ (App Shell & Overlays)

### 3.1. Root Layering chuẩn

Toàn bộ app tổ chức theo 3 lớp `z-index` rõ ràng để không bao giờ đè/che lẫn nhau:

1. **Base Stack (Nội dung + Thanh nổi ngữ cảnh + Bottom Nav):**
   - Khung gốc cố định chiều cao màn hình (`h-[100dvh] pt-safe` trên Web; `VStack(spacing: 0)` trên nền `AppBackgroundView` trên SwiftUI).
   - **Active View Container:** Chuyển tab mượt nhẹ (`opacity 0→1` + `translateY 6–8px→0`).
   - **Persistent Mini-Bar (nếu app có media/timer chạy nền):** Tự xuất hiện ngay phía trên Bottom Bar khi người dùng rời khỏi tab player chính — gồm thanh tiến độ `2.5px`, tiêu đề ngắn, nút `Play/Pause`, `Next`, `Close`; chạm vào thanh nhảy thẳng về màn hình player đầy đủ.
   - **Unified Responsive Bottom Bar (`h = 54px` / `h-12 pb-safe`):**
     - **Mobile (`< 580px` / `< md`):** Icon-only, vùng chạm `min-h-[44–46px]`, active đổi sang màu `accent` + `scale(1.05–1.06)`, badge đếm đỏ (`danger`) góc trên phải khi có mục cần xử lý (`due`).
     - **Desktop (`>= 580px` / `md:`):** Biến thành Bottom Dock gọn (`max-w-[1120px]`): các tab pill (`h-9 px-3 rounded-xl`, active đảo màu `activePillBg` / `activePillText`) bên trái và nút `Settings` tách gọn bên phải.
2. **Floating Utility Layer (`z-45` — Tùy chọn):**
   - **Floating Assistive Bubble:** Nút tròn `50×50` (gradient `accent → violet`) cho tiện ích tra cứu/AI/ghi chú nhanh toàn cục.
   - Hỗ trợ kéo thả tự do trong vùng an toàn, thả tay tự **hít về cạnh trái/phải gần nhất** bằng spring và lưu vị trí `(edge, yFraction)` vào storage; tự giảm opacity còn `0.62` sau `2.8s` không chạm; cho phép bật/tắt trong Settings; nhúng luôn trong cả các màn hình `fullScreenCover`/focus để không bị che mất khi đang làm việc.
3. **Global Toast Layer (`z-50`):**
   - Luôn nằm **cao hơn Bottom Bar** (`bottom-20` / `padding(.bottom, 66)`), tự ẩn sau `4s`, chạm để đóng sớm, hỗ trợ cờ lỗi (`toastErrorBg`) và nút **`Undo`** (`toastUndo`).

### 3.2. Quy tắc Điều hướng & Giữ ngữ cảnh

- **Không tạo thanh điều hướng trùng lặp:** Màn hình con không tự vẽ thêm sidebar/navbar trùng với Bottom Bar. Khi đi sâu vào trang con, dùng **`SubPageHeaderBar`** (`←` Back + đường kẻ dọc `1×18px` + Tiêu đề/Phụ đề + nút phụ bên phải).
- **Preserved Tab State + Double-Tap-to-Root:**
  - Chuyển sang tab khác phải giữ nguyên stack màn hình con, filter và tab phụ đang mở.
  - Chạm vào tab gốc **1 lần từ tab khác** → quay lại đúng vị trí đang dở; chạm **2 lần liên tiếp (`<= 0.45s`)** khi đang ở tab đó → pop toàn bộ về màn hình khởi đầu của tab.
- **Auto-Scroll-to-Top (`ResettableScrollView` pattern):** Mỗi khi đổi tab phụ, filter pill, cấp độ hoặc sang câu hỏi/bước mới, tự động cuộn vùng nội dung về đỉnh (`top`) để tránh kẹt ở giữa trang.
- **Code-Splitting & Launch Splash (Web/PWA):** Lazy-load màn hình phụ và modal nặng; nếu có Splash Screen thì giữ ngắn `~900ms` (`450ms` khi reduced-motion), lưu cờ `sessionStorage` để chỉ hiện 1 lần/phiên và đồng bộ tuyệt đối màu nền theo theme.

---

## 4. Năm Khung Bố Cục Màn Hình Chuẩn (5 Universal Screen Blueprints)

Mọi màn hình trong bất kỳ app nào đều dựng từ 1 trong 5 khung chuẩn sau:

### Mẫu 1: Overview / Dashboard & Progress Explorer
Dùng cho: Trang chủ, lộ trình, tổng quan tiến độ, analytics, tự đánh giá.
- Container cuộn dọc (`max-w-5xl` / `maxWidth: 960`), padding `16px`.
- **Hero / Summary Card:** Avatar/Brand + thông tin tổng quan bên trái + **Circular Score Gauge** (`78–84px`) hoặc **Multi-Segment Progress Bar** bên phải.
- **Quick Switcher / KPI Strip:** Hàng **Circular Status Rings** (`70×70` có halo viền khi chọn) HOẶC **KPI Grid** (`grid-cols-2 lg:grid-cols-4 gap-3`, mỗi thẻ bấm đi thẳng tới module đích).
- **Content Blocks:** Danh sách phân nhóm bằng **Single-Focus AccordionCard** hoặc lưới đối xứng 2–5 cột kèm feed hoạt động mới nhất (`divide-y`).

### Mẫu 2: Multi-Tab Hub & Management / CRUD List
Dùng cho: Thư viện, kho dữ liệu, ôn tập, công cụ đa tab, quản lý tài nguyên.
- **Sticky Frosted Header 2 tầng:**
  - Hàng 1: `Page Title` + badge trạng thái (`due` / count) + nút `IconActionButton` bật tìm kiếm + Primary Action (nếu có).
  - Hàng 2: `SegmentedPillControl` chuyển sub-tab.
  - Hàng 3 (mở khi cần): `ExpandableSearchBar`.
- **Bộ lọc phụ:** `FilterPillStrip` cuộn ngang tự căn giữa (hỗ trợ phân cấp 2–3 tầng nếu dữ liệu lớn).
- **Thân danh sách:** `AccordionCard` hoặc danh sách card đồng nhất; luôn bọc trong `ResettableScrollView`.

### Mẫu 3: Detail Sub-Page / Split Workspace + Side Drawer
Dùng cho: Chi tiết bài học/đối tượng, master-detail, canvas 2D, inspector.
- **Mobile:** Push trang con dùng `SubPageHeaderBar` (`← Back` + divider dọc + tiêu đề + badge) kèm cử chỉ vuốt mép trái để quay lại; hoặc mở chi tiết bằng **Bottom Sheet** kéo xuống để đóng.
- **Desktop / Tablet:** Chuyển linh hoạt sang **Split Workspace** (vùng chính `flex-1 min-w-0` + **Side Drawer** tĩnh `456–480px` bên phải có sẵn nút `Prev / Next` trên header).
- **Cross-Link Banner (khi có quan hệ liên kết):** Card gọn hiển thị chip liên kết `← Previous` / `→ Next` bằng flow-wrap chip layout để nhảy nhanh giữa các mục liên quan.

### Mẫu 4: Multi-Column Composer / Builder
Dùng cho: Trình lắp ghép nội dung, prompt builder, query builder, form nhiều nhánh song song.
- Header 2 tầng + `ExpandableSearchBar` ẩn/hiện mượt.
- **Live Output / Preview Card** đặt cố định đầu vùng nội dung với các ô điền inline tự co giãn + cụm nút hành động nhanh (`Run`, `Copy`, `Clear`, `Save`).
- **Responsive Columns:** Desktop hiển thị `grid-cols-3` song song; Mobile chuyển thành **Segmented 3 tab** để tránh cuộn dọc quá dài.

### Mẫu 5: Distraction-Free Focus / Practice / Card Stage
Dùng cho: Bài tập tương tác, flashcard, quiz, chế độ rảnh tay, duyệt từng mục (triage/review).
- Trình bày bằng **Full-Screen Modal** trên mobile (`fullScreenCover` / overlay `100dvh`) và **Centered Dialog** (`~440×800`) trên desktop.
- Header gọn (`×` / `←` + tiêu đề + bộ đếm `n / total`) + `FlatProgressBar` phía trên.
- Thân tập trung (`maxWidth: 680–720`): thẻ tương tác hỗ trợ chạm để lật, vuốt trái/phải 60fps hoặc phím tắt (`Space`, `←`, `→`).
- Màn hình tổng kết dùng `CircularScoreGauge` tô màu theo `Score Threshold Palette` + nút làm lại / đóng.

---

## 5. Thư viện Component & Interaction Patterns

### 5.1. Thang Kích thước Nút Responsive

Nguyên tắc chung: **Mobile phóng to hơn 1 bậc (`36–46px`) cho ngón cái; Desktop giữ gọn sắc nét (`28–36px`).**

| Loại nút | Kích thước & Quy chuẩn |
|---|---|
| **Primary Form / Modal CTA** | Mobile `h = 40px` (`h-10`), Desktop `h = 36px` (`md:h-9`), `compact: 36px`, radius `sm (8)` |
| **Toolbar CTA / Segmented Tab** | Mobile `h = 34–36px` (`h-9`), Desktop `h = 32px` (`md:h-8`), radius `sm (8)` |
| **Filter Pill / Sub-section CTA** | Mobile `h = 30–32px` (`h-8`), Desktop `h = 28px` (`md:h-7`), radius `sm (8)` |
| **Subtle Inline Pill (Card/Settings)** | `h = 28px`, padding ngang `10px`, tone `.neutral` / `.danger` đổi màu khi nhấn |
| **Icon Button (Header / Modal / Card)** | Mobile `32–36px` (`w-9 h-9`), Desktop `32px` (`w-8 h-8`), radius `sm (8)` |
| **Bottom Nav Slot (Mobile)** | `min-h-[44–46px]` trong thanh `h = 54px` + safe area |

> **Bắt buộc:** Web gắn `type="button"` (trừ nút submit) + `cursor-pointer`; SwiftUI gắn `.buttonStyle(.plain)` + `.contentShape(...)`. Mọi nút icon-only đều có label trợ năng và tooltip.

### 5.2. Segmented Control & Auto-Centering Filter Pill Strip

- **Segmented Control (2–4 lựa chọn cố định):** Track nền `subtleBg` (`padding 4px`, radius `md`), tab đang chọn nền `cardBg` + bóng rất nhẹ, có **Sliding Indicator** trượt mượt (CSS `translate3d` hoặc SwiftUI `matchedGeometryEffect`, tự tắt khi reduced-motion). Hỗ trợ badge số `tabular-nums`.
- **Auto-Centering Filter Pill Strip:** Dải cuộn ngang (`no-scrollbar` / `showsIndicators: false`), pill đang chọn đảo màu (`activePillBg` / `activePillText`), mỗi lần chọn hoặc đổi state tự cuộn mượt đưa pill vào chính giữa khung nhìn (`scrollTo` center).

### 5.3. Single-Focus AccordionCard & Expandable Search Bar

- **AccordionCard:** Viền chuyển `border → activeBorder` + bóng nhẹ khi mở; chevron xoay `-90° ↔ 0°`; nút phụ trong phần header tách khỏi vùng toggle (`stopPropagation` trên Web, tách `Button` trên SwiftUI). Web dùng CSS Grid `grid-rows-[0fr]` ↔ `grid-rows-[1fr]` (không hardcode `max-height`).
- **Expandable Search Bar:** Ẩn sau `IconActionButton` kính lúp; khi mở hiện thanh `h = 38–40px`, nền `inputBg`, viền `inputBorder` (đổi sang `selectedBorder` khi focus), có nút `xmark.circle.fill` xóa nhanh.

### 5.4. SheetModal, Side Drawer, In-Modal Sub-View & Inline Confirmation

- **SheetModal:** Mobile neo đáy (`rounded-t-3xl`, drag handle `40×5px`, `.presentationDetents([.medium, .large])` hoặc `max-h-[90dvh]`), Desktop căn giữa (`rounded-2xl`, `max-w-md/lg`). Bố cục 3 tầng cố định: Header (`shrink-0`) → Body cuộn độc lập → Footer (`shrink-0`).
- **In-Modal Sub-View (Chống xếp chồng Modal):** Khi cần đi sâu trong modal (vd: `Settings → Data & Backup`), đổi `page` state ngay trong cùng modal, thay header bằng nút `< Back` + tiêu đề mới, gắn hiệu ứng `flip-reveal`.
- **Inline Confirmation (Cấm `window.confirm` / system alert):**
  - Thao tác nguy hiểm (`Delete`, `Reset`, `Restore`) mở rộng hộp xác nhận ngay tại chỗ (nền `rose.softBg`, viền `rose.border`) với tóm tắt tác động + 2 nút `Cancel` và `Confirm` (`danger`).

### 5.5. Profile, Backup, Multi-Tier Engine & Quick-Input Helpers

- **Profile Identity Block:** Avatar tròn tự nén ảnh (`max 400px`, JPEG `0.82`), tự fallback sang chữ cái đầu (`initials`) hoặc icon trên nền `palette.softBg`; đi kèm ô tên và cặp nút `Upload/Change Photo` + `Remove`.
- **Data Backup Sub-View:** Hàng stat tile nhỏ (`tabular-nums`) + cặp nút `Export` / `Import` (`.json`) đa nền tảng (iOS `fileExporter`/`fileImporter` hoặc Web Share API → macOS `NSSavePanel`/`NSOpenPanel` hoặc Browser Download → Clipboard fallback) + khối `Reset` có Inline Confirmation.
- **Multi-Tier Engine / Quota-Safe Control (cho tính năng AI / Cloud / TTS):**
  - Cung cấp bộ chọn 3 chế độ (`Cloud AI + Cache` / `Cache + Local` / `Local Only`) để người dùng chủ động bảo vệ quota.
  - Hiển thị số lượng & dung lượng cache offline kèm nút `Clear`.
  - Khi lỗi quota hoặc thiếu API key, hiện **Actionable Banner** màu `amber`/`rose` có sẵn nút `Retry` hoặc `Open Settings`, đồng thời tự fallback sang engine cục bộ.
- **Quick-Input Helper Bar:** Dải phím cuộn ngang kích thước `34×34px` đặt ngay dưới ô nhập khi người dùng hay cần chèn ký tự đặc biệt, dấu, ký hiệu hoặc token nhanh.
- **Auto-Sizing Inline Input (Web):** Dùng kỹ thuật CSS Grid mirror `<span>` vô hình để ô điền trong câu tự co giãn đúng độ dài chữ đang gõ (zero JS measurement).

### 5.6. Data Visualization, Proportional Tables & Selectable Text

- **Flat & Multi-Segment Progress Bar:** Cao `6px` (`2.5px` trên mini-player), bo tròn dạng `Capsule`. Khi cần biểu diễn nhiều mức độ hoàn thành, dùng thanh 2 đoạn (`success` + `warning`, khe `1px`).
- **Circular Score Gauge & Status Ring Switcher:** Vòng tròn bắt đầu từ `-90°`, `lineCap: round`, số `%` `tabular-nums` ở giữa, màu lấy tự động từ `Score Threshold Palette` (hoặc `DomainPalette` với ring switcher).
- **Pixel-Aligned Proportional Table:** Khi vẽ bảng nhiều cột trên màn hình hẹp, chia độ rộng theo trọng số (`weights`) làm tròn xuống từng pixel và dồn phần dư vào cột cuối để đường gióng header và body khớp tuyệt đối.
- **Interactive Selectable Text:** Với văn bản học thuật/ngoại ngữ cần thao tác trực tiếp trên từng từ hoặc cụm từ, cho phép double-tap chọn từ / kéo chọn cụm để bật menu hành động nhanh tại chỗ (`Primary Action`, `Secondary`, `Copy`) trong khi vẫn giữ thao tác single-tap sạch.
- **High-Density Picker (15–100+ mục):** Khung `nestedBg` gọn (`max-h-[144px]`), 1 hàng gồm category tabs có count + nút đổi chế độ `Chip / List` + nút bật search xuyên nhóm.

### 5.7. Feedback States: Loading, Empty, Error & Toast

- **Loading:** Spinner gọn căn giữa trên đúng nền theme (không nháy trắng), kèm 1 nhãn ngắn (`Loading...`, `Synthesizing...`).
- **Empty State:** Khung viền đứt (`dashed`, `border-inputBorder`), icon `42×42`, tiêu đề + mô tả ngắn + nút CTA tạo/xóa bộ lọc ngay tại chỗ.
- **Error Card:** `max-w-md` (`380px`), viền `rose.border`, icon cảnh báo trên nền `rose.softBg`, thông điệp ngắn và nút `Retry` (`min-h-[44px]`).
- **Toast Notification:** Nổi phía trên Bottom Bar, icon trạng thái + nội dung tối đa 2 dòng + nút `Undo` gạch chân màu `amber-300` cho thao tác xóa/reset.

---

## 6. Hệ thống Motion, Gesture & Scrollbar

### 6.1. Cử chỉ Chuẩn Native

1. **Bottom Sheet Pull-to-Dismiss (Web `useIosSheetMotion` / iOS native `.sheet`):**
   - LIFO `Escape` stack toàn cục (chỉ đóng lớp trên cùng).
   - Chỉ kích hoạt kéo đóng khi mọi vùng cuộn bên trong ở đỉnh (`scrollTop <= 1`) hoặc kéo từ `data-sheet-handle="true"`; loại trừ `TEXTAREA`, `SELECT`, `INPUT` và `data-sheet-no-drag="true"`.
   - Kẹp `dy >= 0`, giảm opacity backdrop theo tỷ lệ kéo, đóng khi vượt `min(130px, 28% height)` hoặc vận tốc `>= 0.48 px/ms`, chặn click nhầm `260ms` sau khi thả.
2. **Edge-Swipe-Back (Quay lại từ mép trái):**
   - Trên iOS `NavigationStack` có custom header: luôn kích hoạt lại `interactivePopGestureRecognizer`.
   - Trên màn hình `fullScreenCover`, modal hoặc macOS/desktop preview: gắn cử chỉ vuốt phải bắt đầu trong `<= 32pt` từ mép trái (ngưỡng đóng `90pt` hoặc predicted `160pt`).
3. **Swipe Card 60fps:** Khóa trục sau `6px` (`|dx| > |dy| * 1.1`), cập nhật trực tiếp transform không gây re-render liên tục, ngưỡng chuyển thẻ `±56px` hoặc `|v| >= 0.35`.
4. **2D Interactive Canvas (nếu app có mindmap/graph):** Dùng `translate(x, y) scale(s)` (2D) tránh GPU tile eviction trên iOS WebKit; cung cấp Dual View (`Canvas` / `Cards`) trên mobile; cụm điều khiển góc dưới-trái (`−`, `100%`, `+`, `Fit`).

### 6.2. Scrollbar & Reduced Motion

- **Web Scrollbar:** Thanh cuộn mảnh `6px` bo tròn `9999px`, track trong suốt, đổi màu theo dark mode (`chunk-scroll`); ẩn scrollbar cho dải filter pill ngang (`no-scrollbar`).
- **Reduced Motion (Bắt buộc):**
  - Web: `@media (prefers-reduced-motion: reduce)` hạ duration xuống `0.01ms`.
  - SwiftUI: đọc `@Environment(\.accessibilityReduceMotion)` để bỏ qua `withAnimation` khi người dùng bật giảm chuyển động.

---

## 7. Nền tảng Di động, Offline-First & Âm thanh

1. **Web / PWA / Capacitor:**
   - Viewport `viewport-fit=cover`, `overscroll-behavior-y: none`, `-webkit-tap-highlight-color: transparent`, Capacitor `ios: { contentInset: 'never' }` để tránh double safe-area padding.
   - Mở khóa Audio/TTS trực tiếp trong user gesture (`onClick`) trước khi phát chuỗi tự động; dùng `navigator.wakeLock` cho chế độ rảnh tay và tự xin lại khi tab visible.
2. **Tìm kiếm Không dấu Đa ngôn ngữ:**
   - Chuẩn hóa truy vấn tìm kiếm bằng cách bỏ dấu (`NFD` / `.diacriticInsensitive`) + ánh xạ `đ/Đ → d/D` + không phân biệt hoa/thường để người dùng gõ nhanh không cần gõ dấu.
3. **Độc quyền Âm thanh & Dọn dẹp Tài nguyên:**
   - Nối dây độc quyền giữa âm thanh ngắn (TTS/SFX) và âm thanh nền (Audio Deck/Music): bắt đầu nguồn này tự dừng/tạm dừng nguồn kia.
   - Mọi màn hình có phát âm thanh phải dừng playback khi rời màn hình (`onDisappear` / `unmount` / nhấn Back).

---

## 8. Accessibility, Keyboard & Pre-Ship QA Checklist

### 8.1. Quy tắc Phím tắt & Trợ năng

- **Phím tắt toàn cục:** Luôn bỏ qua khi focus đang nằm trong `INPUT`, `TEXTAREA`, `SELECT`.
- **Phím tắt form:** `Cmd/Ctrl + Enter` để submit trong `<textarea>`, `Enter` cho input 1 dòng, `Escape` đóng lớp trên cùng (LIFO).
- **ARIA / Accessibility bắt buộc:**
  - Modal: `role="dialog" aria-modal="true"` · Tabs: `role="tablist"` / `role="tab" aria-selected` · Switch: `role="switch" aria-checked` · Progress: `role="progressbar"` / `.accessibilityValue` · Accordion: `aria-expanded` · Toast: `role="status"`.

### 8.2. Pre-Ship QA Checklist (Dùng cho mọi Màn hình & mọi App mới)

- [ ] **Layout & Navigation:** Tuân thủ đúng 1 trong 5 Screen Blueprints; không tạo thanh nav trùng với `UnifiedBottomBar`; giữ state khi đổi tab + hỗ trợ double-tap-to-root; tự cuộn về đầu khi đổi filter/tab.
- [ ] **100% Light + Dark Parity:** Kiểm tra toàn bộ bề mặt (opaque hoặc glass + veil), chữ, viền, input, modal footer, banner lỗi và trạng thái disabled ở cả 2 chế độ.
- [ ] **Typography & Numbers:** Đúng thang chữ chuẩn; mọi số liệu/đếm/`%`/thời gian đều dùng `tabular-nums` / `.monospacedDigit()`; không tràn chữ ngang (`min-w-0` + `truncate` / `.lineLimit(1)`).
- [ ] **Microcopy & Touch Targets:** Nhãn ngắn 1–2 từ, không lặp chữ cạnh icon rõ nghĩa, nút icon-only đủ label + tooltip, kích thước chạm mobile `>= 36–46px`, không phụ thuộc `hover:`.
- [ ] **Gestures & Modals:** Sheet kéo xuống đóng được trên mobile, hỗ trợ vuốt mép trái quay lại kể cả khi dùng custom header, không xếp chồng modal, dùng Inline Confirmation thay cho alert/confirm hệ thống.
- [ ] **Floating & Media Polish:** Nếu có FAB nổi (`z-45`) thì kéo-thả hít cạnh + tự mờ khi idle; nếu có audio nền thì hiện Mini-Player phía trên Bottom Bar và đảm bảo độc quyền âm thanh.
- [ ] **Complete States & Offline:** Đủ Loading, Empty (viền đứt + CTA), Error (kèm Retry/Settings), Toast nằm trên Bottom Bar (`z-50`, có `Undo` khi xóa/reset), tìm kiếm không dấu và fallback offline mượt mà.
- [ ] **Responsive Check:** Kiểm tra sạch lỗi trên mobile `375px` lẫn desktop/tablet (`>= 580px` / `md:` / `lg:`).
