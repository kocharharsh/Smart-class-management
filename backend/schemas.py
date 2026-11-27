from pydantic import BaseModel
from typing import Optional, List, Any
from datetime import date, time

class ElectiveOption(BaseModel):
    course_id: str
    course_name: Optional[str] = None
    focus_area: Optional[str] = None
    semester: Optional[int] = None
    elective_label: Optional[str] = None

class SemesterCourses(BaseModel):
    semester: int
    elective_label: str
    courses: List[ElectiveOption]

class MainElectiveBucket(BaseModel):
    bucket_name: str
    active_course: Optional[ElectiveOption] = None
    upcoming_semesters: List[SemesterCourses] = []

class TimetableEntry(BaseModel):
    timetable_id: int
    group_id: Optional[str] = None
    batch_id: Optional[str] = None
    classroom_id: Optional[str] = None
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
    elective_type: Optional[str] = None
    bucket_name: Optional[str] = None
    basket_name: Optional[str] = None
    elective_options: Optional[List[ElectiveOption]] = None
    chosen_course_id: Optional[str] = None
    chosen_course_name: Optional[str] = None
    is_chosen: Optional[bool] = False
    status: Optional[str] = None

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
    group_id: Optional[str] = None
    batch_id: Optional[str] = None
    branch: Optional[str] = None
    classroom_id: Optional[str] = None
    block: Optional[str] = None
    course_id: str
    course_name: Optional[str] = None
    session_type: str
    day_of_week: str
    slot_no: int
    start_time: time
    end_time: time
    faculty_code: Optional[str] = None
    faculty_name: Optional[str] = None
    status: Optional[str] = None

class InstructorItem(BaseModel):
    faculty_code: str
    full_name: Optional[str] = None
    role: Optional[str] = None
    department: Optional[str] = None

class FacultyAddClassRequest(BaseModel):
    faculty_code: str
    day_of_week: str
    slot_no: int
    course_id: str
    course_name: Optional[str] = None
    session_type: str = "L"
    classroom_id: Optional[str] = None
    batch_or_group: Optional[str] = None
    status: Optional[str] = None

class FacultyAddClassResponse(BaseModel):
    success: bool
    message: str
    timetable_id: int
    faculty_class: FacultyClass

class RoomScheduleEntry(BaseModel):
    timetable_id: int
    group_id: Optional[str] = None
    batch_id: Optional[str] = None
    branch: Optional[str] = None
    day_of_week: str
    slot_no: int
    start_time: time
    end_time: time
    course_id: str
    course_name: Optional[str] = None
    session_type: str
    classroom_id: Optional[str] = None
    block: Optional[str] = None
    capacity: Optional[int] = None
    faculty_code: Optional[str] = None
    faculty_name: Optional[str] = None

class RoomStatusItem(BaseModel):
    classroom_id: str
    capacity: Optional[int] = None
    block: Optional[str] = None
    is_available: bool
    status_label: str
    current_course_id: Optional[str] = None
    current_course_name: Optional[str] = None
    current_entity: Optional[str] = None
    current_faculty: Optional[str] = None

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
    current_semester: int
    main_elective_buckets: List[MainElectiveBucket] = []
    general_elective_courses: List[ElectiveOption] = []
    baskets: Optional[List[Any]] = []
