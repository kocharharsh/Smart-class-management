from pydantic import BaseModel
from typing import Optional, List, Any
from datetime import date, time

class ElectiveOption(BaseModel):
    course_id: str
    course_name: Optional[str] = None
    focus_area: Optional[str] = None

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
    is_elective: Optional[bool] = False
    basket_name: Optional[str] = None
    elective_options: Optional[List[ElectiveOption]] = None
    chosen_course_id: Optional[str] = None
    chosen_course_name: Optional[str] = None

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

class ElectiveBasket(BaseModel):
    basket_name: str
    courses: List[ElectiveOption]

class BatchElectivesResponse(BaseModel):
    batch_id: str
    canonical_batch_id: str
    year: int
    branch: str
    group_id: str
    baskets: List[ElectiveBasket]
