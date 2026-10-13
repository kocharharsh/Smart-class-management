# Smart Class Display and Intelligent Room Booking System

This project contains a full-stack solution for managing university timetables and booking classrooms, consisting of a FastAPI backend and a React/Vite frontend.

## Prerequisites
- Node.js (v18+)
- Python (3.10+)
- PostgreSQL Database with the required schemas installed

## Database Setup
1. Ensure your PostgreSQL instance is running.
2. Create your database and import the provided schema:
   ```bash
   createdb -U postgres Class_management
   psql -U postgres -d Class_management -f database/schema.sql
   ```
3. Open `backend/.env` (copy from `backend/.env.example`) and update `DATABASE_URL` with your actual database credentials.
   Format: `postgresql://[username]:[password]@localhost:[port]/[database_name]`

## Backend Setup (FastAPI)
The backend uses FastAPI and `asyncpg` for fast, asynchronous database queries.

1. Open a terminal and navigate to the `backend` folder:
   ```bash
   cd backend
   ```
2. Create and activate a virtual environment (optional but recommended):
   ```bash
   python -m venv venv
   # On Windows:
   .\venv\Scripts\activate
   # On Mac/Linux:
   source venv/bin/activate
   ```
3. Install dependencies:
   ```bash
   pip install -r requirements.txt
   ```
4. Run the development server:
   ```bash
   uvicorn main:app --reload
   ```
   The backend will start at `http://localhost:8000`. API documentation is available at `http://localhost:8000/docs`.

## Frontend Setup (React + Vite)
The frontend is a fast React application styled with Tailwind CSS.

1. Open a new terminal and navigate to the `frontend` folder:
   ```bash
   cd frontend
   ```
2. Install dependencies:
   ```bash
   npm install
   ```
3. Start the development server:
   ```bash
   npm run dev
   ```
   The frontend will start at `http://localhost:5173` (or `3000`).

## Features
- **Timetable Viewer**: Check class schedules dynamically using the Batch ID. Colors separate Lectures, Tutorials, and Practicals.
- **Free Slots Finder**: Input a Batch ID to find which periods they have no classes scheduled.
- **Room Finder**: Select a Day and Slot to list all available rooms.
- **Intelligent Booking**: Request room bookings with form validation. If a booking clashes with an existing class or another booking, the PostgreSQL trigger prevents it and the error message is beautifully displayed in the UI.
