from pydantic import BaseModel
from typing import Optional, List
from datetime import date, time

class TimetableEntry(BaseModel):
    timetable_id: int
    group_id: str
    batch_id: Optional[str]
    classroom_id: str
    course_id: str
    course_name: Optional[str] = None
    session_type: str
    faculty_code: Optional[str] = None
    faculty_name: Optional[str] = None
    day_of_week: str
    slot_no: int
    start_time: time
    end_time: time

class FreeSlot(BaseModel):
    day_of_week: str
    slot_no: int
    start_time: time
    end_time: time

class FreeRoom(BaseModel):
    classroom_id: str
    capacity: Optional[int] = None
    block: Optional[str] = None

class FacultyClass(BaseModel):
    timetable_id: int
    group_id: str
    batch_id: Optional[str]
    classroom_id: str
    course_id: str
    course_name: Optional[str] = None
    session_type: str
    day_of_week: str
    slot_no: int
    start_time: time
    end_time: time

class BookingRequest(BaseModel):
    faculty_code: Optional[str] = None
    classroom_id: str
    booking_date: date
    start_time: time
    end_time: time
    reason: Optional[str] = ""

class BookingResponse(BaseModel):
    status: str
    message: str
