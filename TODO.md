# 📋 Class Manager – Project Development To-Do List & Roadmap

A comprehensive checklist and development roadmap for the **Smart Class Display and Intelligent Room Booking System** (FastAPI + React/Vite + PostgreSQL).

---

## 🚀 Status Overview
- [x] Core PostgreSQL schema & stored procedures (`sp_book_room`, `sp_common_free_slots`, `fn_is_room_free`)
- [x] Basic FastAPI API endpoints (`/timetable`, `/batch/.../electives`, `/free-slots`, `/rooms/free`, `/booking`)
- [x] Frontend timetable viewer with dynamic elective selection
- [x] Multi-batch mutual free slot finder
- [x] Free room finder with instant booking modal
- [x] Classroom data sanitization: removed 22 fake faculty codes & placeholders from `classroom`
- [x] Date-aware room availability: `/rooms/free` API & UI now exclude active bookings in `booking_request`
- [x] Exclusive Master Timetable Reload: loaded 4,877 records exclusively from `Combined_Timetable_July_to_Dec_2026.xlsx` (`Master Combined` sheet)
- [x] Extended schedule hours through Slot 13 (6:50 PM / 18:50) across backend, frontend, and room viewers
- [x] Room Weekly Schedule viewer: added `GET /room/{classroom_id}/schedule` and interactive modal in Rooms UI
- [x] Universal Batch & Group Timetable Resolution:
  - Branch aliases reverse mapping (`3COE1` -> `3C1`, `2ENC1` -> `2O1`, `1AIML1` -> `1X1`)
  - Sub-batch digit normalization (`1A11` -> `1A1A`, `2X11` -> `2X1A`, `4C11` -> `4C1A`)
  - Direct lecture group timetable & elective lookups (`1A1`, `2C1`, `3C1`, `4C1`, `1X1`)
  - Nullable classroom resilience: fixed serialization crashes on unassigned rooms and display as `Room TBD`
  - Multi-batch free slots resolution with comma-separated and mixed group/batch support
- [x] Unscheduled Classrooms Pruned: temporarily removed 46 rooms with zero scheduled classes to `classroom_unassigned` table (easily restorable via `restore_unscheduled_rooms.py`)
- [x] Room Capacity Calibration: updated `classroom.capacity` for all 238 rooms based on maximum concurrent batches attending class at a time (batch strength = 30; 1 batch = 30, 8 batches = 240, 10 batches = 300, etc.)
  - Set specific overrides: `LT101-103` (500), `LT301-303` & `LP106` (250), `L302, L408, L002, L102` (30), `G325` (60)
- [x] Booking Page Block Filter: restricted free room search and booking strictly to main academic blocks: **F**, **E**, **B**, **C**, **D**, **G**, **L (CSED)**, **LP**, **LT**, and **TAN (T-Block)**; added interactive Block filter dropdown in UI
- [x] Interactive Batch Selector Dropdowns: added cascading, text-searchable dropdowns for Year (1-4), Department / Code, and Batch No with progressive reveal, bi-directional synchronization with the Whole Batch Code input box, and real-time filtering.

---

## 📌 Phase 1: Immediate Enhancements & Quick Wins
- [ ] **Faculty Timetable UI**
  - [ ] Add a new route `/faculty` in React frontend
  - [ ] Implement faculty search / autocomplete by `faculty_code` or name (calling `GET /faculty/{faculty_code}`)
  - [ ] Render weekly schedule grid customized for instructors
- [ ] **Booking Management & History**
  - [ ] Backend: Add `GET /bookings` (filter by faculty or date range) and `DELETE /booking/{booking_id}` (cancellation)
  - [ ] Frontend: Add a "My Bookings" tab/modal in Rooms page to view existing bookings and cancel upcoming slots
- [ ] **Health & System Status Check**
  - [ ] Add `GET /health` endpoint checking DB connection pool latency and status
- [ ] **Data Sanitization & Input Validation**
  - [ ] Add Pydantic validation for room booking times and day bounds
  - [ ] Prevent past-date booking submissions on backend

---

## 🔐 Phase 2: Authentication & Access Control (RBAC)
- [ ] **User Model & Authentication System**
  - [ ] Add `users` table in PostgreSQL with roles: `student`, `faculty`, `admin`
  - [ ] Implement JWT token authentication (`POST /auth/login`, `POST /auth/register`, `POST /auth/refresh`)
  - [ ] Protect sensitive endpoints (`POST /booking`, `DELETE /booking/{id}`) with faculty/admin role guards
- [ ] **Admin Moderation Portal**
  - [ ] Add `/admin` route in React with role protection
  - [ ] Pending booking approval/rejection flow
  - [ ] Admin management for classroom inventory, maintenance status, and capacity overrides
- [ ] **Persistent User Preferences**
  - [ ] Save student default batch & elective selections in `localStorage` or user profile

---

## ⚡ Phase 3: Advanced Features & Smart Display
- [ ] **Multi-Slot & Lab Bookings**
  - [ ] Support booking contiguous blocks (e.g., 2-3 consecutive periods for labs/workshops)
  - [ ] Backend atomic validation for multi-slot availability
- [ ] **Live "Smart Class Display" Kiosk Mode**
  - [ ] Fullscreen digital signage view showing:
    - Current ongoing class in each room / block
    - Next upcoming class & countdown
    - Room status badges: `In Session`, `Available Now`, `Booked`
  - [ ] Auto-refresh polling / WebSocket updates every 60 seconds
- [ ] **Export & Calendar Sync**
  - [ ] Export batch timetable to `.ics` (iCalendar / Google Calendar / Apple Calendar sync)
  - [ ] Export printable PDF timetable with color coding for Lectures, Tutorials, and Labs

---

## 🧪 Phase 4: Testing & Reliability
- [ ] **Backend Test Suite**
  - [ ] Setup `pytest`, `pytest-asyncio`, and `httpx` for API testing
  - [ ] Write unit tests for batch normalization (`normalize_batch_id`)
  - [ ] Write integration tests for timetable queries, free slot detection, and booking clash triggers
- [ ] **Frontend Tests & Error Boundaries**
  - [ ] Add React Error Boundaries around views
  - [ ] Add unit tests for API wrappers and utility functions using Vitest
- [ ] **Database Migrations**
  - [ ] Introduce Alembic or versioned migration runner for clean database schema changes

---

## 🚢 Phase 5: Containerization, Deployment & CI/CD
- [ ] **Dockerization**
  - [ ] Create `Dockerfile` for FastAPI backend
  - [ ] Create multi-stage `Dockerfile` (Nginx + static build) for React frontend
  - [ ] Create `docker-compose.yml` orchestrating FastAPI, React, and PostgreSQL
- [ ] **CI/CD Pipeline**
  - [ ] GitHub Actions workflow for linting, type checks, and running tests on PRs
- [ ] **Production Hardening**
  - [ ] Configure CORS for specific production domains
  - [ ] Add rate limiting (`slowapi` or redis-based) on booking endpoints
  - [ ] Setup structured logging (JSON logs with request tracing)
