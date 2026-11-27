import React, { useState, useEffect, useMemo } from 'react';
import { 
  fetchFacultyClasses, 
  fetchFacultyList, 
  addFacultyClass, 
  deleteFacultyClass 
} from '../api';
import { 
  Search, 
  RotateCcw, 
  AlertCircle, 
  Check, 
  X, 
  Calendar, 
  Clock, 
  DoorOpen, 
  Users,
  Plus,
  Trash2,
  GraduationCap,
  Sparkles,
  CheckCircle2,
  BookOpen
} from 'lucide-react';

const DAYS = ['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY', 'SATURDAY'];

const SLOT_OPTIONS = [
  { no: 1, time: '08:00 - 08:50', labTime: '08:00 - 09:40' },
  { no: 2, time: '08:50 - 09:40', labTime: '08:50 - 10:30' },
  { no: 3, time: '09:40 - 10:30', labTime: '09:40 - 11:20' },
  { no: 4, time: '10:30 - 11:20', labTime: '10:30 - 12:10' },
  { no: 5, time: '11:20 - 12:10', labTime: '11:20 - 13:00' },
  { no: 6, time: '12:10 - 13:00', labTime: '12:10 - 13:50' },
  { no: 7, time: '13:00 - 13:50', labTime: '13:00 - 14:40' },
  { no: 8, time: '13:50 - 14:40', labTime: '13:50 - 15:30' },
  { no: 9, time: '14:40 - 15:30', labTime: '14:40 - 16:20' },
  { no: 10, time: '15:30 - 16:20', labTime: '15:30 - 17:10' },
  { no: 11, time: '16:20 - 17:10', labTime: '16:20 - 18:00' },
  { no: 12, time: '17:10 - 18:00', labTime: '17:10 - 18:50' },
  { no: 13, time: '18:00 - 18:50', labTime: '18:00 - 19:40' },
  { no: 14, time: '18:50 - 19:40', labTime: '18:50 - 20:30' },
];

const FacultyTimetable = () => {
  const [facultyInput, setFacultyInput] = useState('');
  const [selectedFaculty, setSelectedFaculty] = useState('');
  const [facultyList, setFacultyList] = useState([]);
  const [schedule, setSchedule] = useState([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [successMsg, setSuccessMsg] = useState('');
  const [dropdownOpen, setDropdownOpen] = useState(false);

  // Tabs state: Active Day Tab
  const [activeDay, setActiveDay] = useState('MONDAY');

  // Modal state for adding a class
  const [isAddModalOpen, setIsAddModalOpen] = useState(false);
  const [modalLoading, setModalLoading] = useState(false);
  const [modalError, setModalError] = useState('');
  const [formData, setFormData] = useState({
    day_of_week: 'MONDAY',
    slot_no: 1,
    session_type: 'L',
    course_id: '',
    course_name: '',
    classroom_id: '',
    batch_or_group: '',
    status: ''
  });

  // Load faculty list for autocomplete
  useEffect(() => {
    let isMounted = true;
    async function loadList() {
      try {
        const list = await fetchFacultyList();
        if (isMounted) {
          setFacultyList(list || []);
        }
      } catch (e) {
        console.error('Failed to load faculty list:', e);
      }
    }
    loadList();
    return () => { isMounted = false; };
  }, []);

  // Filter faculty list for autocomplete
  const filteredFaculty = useMemo(() => {
    const q = facultyInput.trim().toUpperCase();
    return facultyList.filter(item => {
      const codeMatch = item.faculty_code && item.faculty_code.toUpperCase().includes(q);
      const nameMatch = item.full_name && item.full_name.toUpperCase().includes(q);
      return codeMatch || nameMatch;
    }).slice(0, 50);
  }, [facultyList, facultyInput]);

  // Load schedule for selected faculty
  const handleSelectFaculty = async (code) => {
    if (!code) return;
    const cleanCode = code.trim().toUpperCase();
    setSelectedFaculty(cleanCode);
    setFacultyInput(cleanCode);
    setDropdownOpen(false);
    setLoading(true);
    setError('');
    setSuccessMsg('');

    try {
      const data = await fetchFacultyClasses(cleanCode);
      setSchedule(data || []);
      if (!data || data.length === 0) {
        setError(`No scheduled classes found for faculty code '${cleanCode}'. You can add classes manually.`);
      } else {
        // Auto-select the first day that has classes
        const dayWithClasses = DAYS.find(d => data.some(item => item.day_of_week === d));
        if (dayWithClasses) {
          setActiveDay(dayWithClasses);
        }
      }
    } catch (err) {
      console.error(err);
      setError(err.message || 'Failed to load faculty timetable');
      setSchedule([]);
    } finally {
      setLoading(false);
    }
  };

  const handleReset = () => {
    setFacultyInput('');
    setSelectedFaculty('');
    setSchedule([]);
    setError('');
    setSuccessMsg('');
  };

  // Group schedule by day
  const classesByDay = useMemo(() => {
    const map = {};
    for (const d of DAYS) {
      map[d] = [];
    }
    for (const item of schedule) {
      const d = (item.day_of_week || '').toUpperCase();
      if (map[d]) {
        map[d].push(item);
      }
    }
    // Sort each day's classes by slot_no
    for (const d of DAYS) {
      map[d].sort((a, b) => a.slot_no - b.slot_no);
    }
    return map;
  }, [schedule]);

  // Active day's classes
  const activeDayClasses = useMemo(() => {
    return classesByDay[activeDay] || [];
  }, [classesByDay, activeDay]);

  const selectedFacultyObj = useMemo(() => {
    return facultyList.find(f => f.faculty_code && f.faculty_code.toUpperCase() === selectedFaculty);
  }, [facultyList, selectedFaculty]);

  // Open modal prefilled
  const openAddClassModal = (day = activeDay) => {
    setFormData({
      day_of_week: day,
      slot_no: 1,
      session_type: 'L',
      course_id: '',
      course_name: '',
      classroom_id: '',
      batch_or_group: '',
      status: ''
    });
    setModalError('');
    setIsAddModalOpen(true);
  };

  // Submit manual class addition
  const handleAddClassSubmit = async (e) => {
    e.preventDefault();
    if (!selectedFaculty) {
      setModalError('Please select or enter a faculty code first.');
      return;
    }
    if (!formData.course_id.trim()) {
      setModalError('Course Code is required.');
      return;
    }

    setModalLoading(true);
    setModalError('');

    try {
      const payload = {
        faculty_code: selectedFaculty,
        day_of_week: formData.day_of_week,
        slot_no: parseInt(formData.slot_no, 10),
        session_type: formData.session_type,
        course_id: formData.course_id.trim().toUpperCase(),
        course_name: formData.course_name.trim() || formData.course_id.trim().toUpperCase(),
        classroom_id: formData.classroom_id.trim().toUpperCase() || null,
        batch_or_group: formData.batch_or_group.trim().toUpperCase() || null,
        status: formData.status.trim() || null
      };

      const res = await addFacultyClass(payload);
      if (res.success && res.faculty_class) {
        setSchedule(prev => [...prev, res.faculty_class]);
        setIsAddModalOpen(false);
        setActiveDay(payload.day_of_week);
        setSuccessMsg(`Class ${payload.course_id} added successfully for ${payload.day_of_week} Slot ${payload.slot_no}!`);
        setTimeout(() => setSuccessMsg(''), 4000);
      }
    } catch (err) {
      setModalError(err.message || 'Failed to add class.');
    } finally {
      setModalLoading(false);
    }
  };

  // Delete a class
  const handleDeleteClass = async (timetableId, e) => {
    e.stopPropagation();
    if (!window.confirm('Are you sure you want to remove this class from your timetable?')) {
      return;
    }

    try {
      await deleteFacultyClass(timetableId);
      setSchedule(prev => prev.filter(c => c.timetable_id !== timetableId));
      setSuccessMsg('Class removed from schedule.');
      setTimeout(() => setSuccessMsg(''), 3000);
    } catch (err) {
      alert(err.message || 'Failed to delete class');
    }
  };

  const getSessionStyle = (type) => {
    const t = (type || '').toUpperCase();
    if (t === 'P' || t === 'LAB' || t === 'PRACTICAL') {
      return {
        badge: 'bg-[#0D5C46]/10 text-[#0D5C46] dark:bg-[#0D5C46]/25 dark:text-[#34D399] border-[#0D5C46]/20',
        label: 'Practical (P)',
        dot: 'bg-[#0D5C46]'
      };
    }
    if (t === 'T' || t === 'TUT') {
      return {
        badge: 'bg-[#B45309]/10 text-[#B45309] dark:bg-[#B45309]/25 dark:text-[#FBBF24] border-[#B45309]/20',
        label: 'Tutorial (T)',
        dot: 'bg-[#B45309]'
      };
    }
    return {
      badge: 'bg-[#1C1917]/5 text-[#1C1917] dark:bg-white/10 dark:text-[#F5F5F4] border-[#EAE5DE] dark:border-[#2E2A25]',
      label: 'Lecture (L)',
      dot: 'bg-[#1C1917] dark:bg-white'
    };
  };

  return (
    <div className="h-full w-full flex flex-row gap-2 overflow-hidden relative">
      {/* Left Input Sidebar */}
      <div className="w-80 shrink-0 h-full bg-white dark:bg-[#1E1B18] border-r border-[#EAE5DE] dark:border-[#2E2A25] flex flex-col justify-between p-4 z-20 overflow-y-auto">
        <div className="space-y-5">
          {/* Header */}
          <div>
            <div className="flex items-center gap-2 mb-1">
              <span className="w-2 h-2 rounded-full bg-[#C2410C]" />
              <h2 className="font-serif text-lg font-semibold tracking-tight text-[#1C1917] dark:text-[#F5F5F4]">
                Faculty Timetable
              </h2>
            </div>
            <p className="text-xs text-[#78716C] dark:text-[#A8A29E] leading-relaxed">
              Select or enter your faculty code to view your classes organized day-by-day in tabs, or add new classes.
            </p>
          </div>

          {/* Search Input with Autocomplete */}
          <div className="relative">
            <label className="block text-[11px] font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1.5 uppercase tracking-wider">
              Faculty Code / Name
            </label>
            <div className="relative">
              <input
                type="text"
                value={facultyInput}
                onChange={(e) => {
                  setFacultyInput(e.target.value);
                  setDropdownOpen(true);
                }}
                onFocus={() => setDropdownOpen(true)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter' && facultyInput.trim()) {
                    handleSelectFaculty(facultyInput);
                  }
                }}
                placeholder="e.g. ABP, JSK, TA3, MNK-RA..."
                className="w-full h-10 pl-9 pr-8 text-xs font-mono font-medium rounded-lg border border-[#EAE5DE] dark:border-[#2E2A25] bg-[#FAF8F5] dark:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4] focus:outline-none focus:ring-1 focus:ring-[#C2410C]"
              />
              <Search className="w-4 h-4 text-[#78716C] absolute left-3 top-3 pointer-events-none" />
              {facultyInput && (
                <button
                  type="button"
                  onClick={() => {
                    setFacultyInput('');
                    setDropdownOpen(false);
                  }}
                  className="absolute right-2.5 top-2.5 text-[#78716C] hover:text-[#1C1917] dark:hover:text-white"
                >
                  <X className="w-4 h-4" />
                </button>
              )}
            </div>

            {/* Autocomplete Dropdown */}
            {dropdownOpen && filteredFaculty.length > 0 && (
              <div className="absolute left-0 right-0 top-full mt-1 max-h-60 overflow-y-auto rounded-lg border border-[#EAE5DE] dark:border-[#2E2A25] bg-white dark:bg-[#1E1B18] shadow-lg z-50 divide-y divide-[#EAE5DE]/60 dark:divide-[#2E2A25]">
                {filteredFaculty.map((item) => (
                  <div
                    key={item.faculty_code}
                    onClick={() => handleSelectFaculty(item.faculty_code)}
                    className="p-2.5 hover:bg-[#FAF8F5] dark:hover:bg-[#25221F] cursor-pointer transition-colors flex items-center justify-between text-left"
                  >
                    <div>
                      <span className="font-mono font-bold text-xs text-[#1C1917] dark:text-[#F5F5F4]">
                        {item.faculty_code}
                      </span>
                      {item.full_name && item.full_name !== item.faculty_code && (
                        <span className="text-[11px] text-[#78716C] dark:text-[#A8A29E] ml-2 font-sans truncate">
                          {item.full_name}
                        </span>
                      )}
                    </div>
                    {item.role && (
                      <span className="text-[9px] px-1.5 py-0.5 rounded uppercase font-semibold tracking-wider bg-[#EAE5DE]/50 dark:bg-[#2E2A25] text-[#78716C] dark:text-[#A8A29E]">
                        {item.role === 'TEACHING_ASSISTANT' ? 'TA' : item.role === 'RESEARCH_ASSOCIATE' ? 'RA' : 'Faculty'}
                      </span>
                    )}
                  </div>
                ))}
              </div>
            )}
          </div>

          {/* Quick Action Buttons */}
          <div className="flex gap-2">
            <button
              type="button"
              onClick={() => handleSelectFaculty(facultyInput)}
              disabled={!facultyInput.trim() || loading}
              className="flex-1 h-9 px-3 bg-[#1C1917] dark:bg-[#F5F5F4] text-white dark:text-[#1C1917] text-xs font-medium rounded-lg hover:bg-black dark:hover:bg-white transition-colors disabled:opacity-40 disabled:cursor-not-allowed flex items-center justify-center gap-1.5 cursor-pointer shadow-xs"
            >
              <Search className="w-3.5 h-3.5" />
              <span>{loading ? 'Loading...' : 'View Schedule'}</span>
            </button>
            {(selectedFaculty || schedule.length > 0) && (
              <button
                type="button"
                onClick={handleReset}
                className="h-9 px-3 border border-[#EAE5DE] dark:border-[#2E2A25] text-[#78716C] dark:text-[#A8A29E] hover:text-[#1C1917] dark:hover:text-[#F5F5F4] rounded-lg transition-colors flex items-center justify-center cursor-pointer"
                title="Reset"
              >
                <RotateCcw className="w-3.5 h-3.5" />
              </button>
            )}
          </div>

          {/* Selected Faculty Card */}
          {selectedFaculty && (
            <div className="p-3.5 rounded-xl border border-[#EAE5DE] dark:border-[#2E2A25] bg-[#FAF8F5]/80 dark:bg-[#25221F]/80 space-y-2.5">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold text-[#78716C] dark:text-[#A8A29E] uppercase tracking-wider">
                  Active Faculty
                </span>
                <span className="font-mono font-bold text-sm text-[#C2410C]">
                  {selectedFaculty}
                </span>
              </div>
              {selectedFacultyObj?.full_name && selectedFacultyObj.full_name !== selectedFaculty && (
                <div className="text-xs font-medium text-[#1C1917] dark:text-[#F5F5F4] truncate">
                  {selectedFacultyObj.full_name}
                </div>
              )}
              <div className="flex items-center justify-between text-[11px] text-[#78716C] dark:text-[#A8A29E] pt-2 border-t border-[#EAE5DE] dark:border-[#2E2A25]">
                <span>Total Classes:</span>
                <span className="font-semibold text-[#1C1917] dark:text-[#F5F5F4]">
                  {schedule.length} session{schedule.length === 1 ? '' : 's'}
                </span>
              </div>

              {/* Add Class Button inside Card */}
              <button
                type="button"
                onClick={() => openAddClassModal(activeDay)}
                className="w-full mt-2 h-8 px-3 rounded-lg bg-[#C2410C] hover:bg-[#9A3412] text-white text-xs font-medium transition-colors flex items-center justify-center gap-1.5 cursor-pointer shadow-2xs"
              >
                <Plus className="w-3.5 h-3.5" />
                <span>Add Class to Timetable</span>
              </button>
            </div>
          )}

          {/* Messages */}
          {successMsg && (
            <div className="p-3 bg-emerald-50 dark:bg-emerald-950/30 border border-emerald-200 dark:border-emerald-900 rounded-lg flex items-center gap-2 text-xs text-emerald-700 dark:text-emerald-400">
              <CheckCircle2 className="w-4 h-4 shrink-0" />
              <span>{successMsg}</span>
            </div>
          )}

          {error && (
            <div className="p-3 bg-red-50 dark:bg-red-950/30 border border-red-200 dark:border-red-900 rounded-lg flex items-start gap-2 text-xs text-red-600 dark:text-red-400">
              <AlertCircle className="w-4 h-4 shrink-0 mt-0.5" />
              <span>{error}</span>
            </div>
          )}
        </div>

        {/* Footer info */}
        <div className="text-[10px] text-[#78716C] dark:text-[#A8A29E] pt-4 border-t border-[#EAE5DE] dark:border-[#2E2A25]">
          Classes are organized day-by-day in tabs. You can view, add, or remove teaching sessions anytime.
        </div>
      </div>

      {/* Main Timetable View Area (Tabs Based) */}
      <div className="flex-1 h-full flex flex-col overflow-hidden bg-[#FAF8F5] dark:bg-[#141210] p-2">
        {selectedFaculty ? (
          <div className="flex-1 min-h-0 w-full h-full flex flex-col overflow-hidden bg-white dark:bg-[#1E1B18] rounded-xl border border-[#EAE5DE] dark:border-[#2E2A25] shadow-sm">
            {/* Top Toolbar with Day Tabs */}
            <div className="border-b border-[#EAE5DE] dark:border-[#2E2A25] bg-[#FAF8F5]/60 dark:bg-[#25221F]/60 px-3 pt-2">
              <div className="flex items-center justify-between mb-2">
                <div className="flex items-center gap-2">
                  <h3 className="font-serif text-sm font-semibold tracking-tight text-[#1C1917] dark:text-[#F5F5F4]">
                    Weekly Schedule
                  </h3>
                  <span className="text-[10px] text-[#C2410C] font-mono font-bold px-1.5 py-0.5 rounded bg-[#C2410C]/10">
                    {selectedFaculty}
                  </span>
                </div>

                {/* Add Class Button in Top Toolbar */}
                <button
                  type="button"
                  onClick={() => openAddClassModal(activeDay)}
                  className="h-7 px-2.5 rounded-lg bg-[#1C1917] dark:bg-[#F5F5F4] hover:bg-black dark:hover:bg-white text-white dark:text-[#1C1917] text-[11px] font-medium transition-colors flex items-center gap-1 cursor-pointer shadow-xs"
                >
                  <Plus className="w-3 h-3" />
                  <span>Add Class</span>
                </button>
              </div>

              {/* Day Tabs */}
              <div className="flex items-center gap-1.5 overflow-x-auto pb-2 scrollbar-none">
                {DAYS.map(day => {
                  const count = classesByDay[day]?.length || 0;
                  const isActive = activeDay === day;
                  return (
                    <button
                      key={day}
                      type="button"
                      onClick={() => setActiveDay(day)}
                      className={`px-3 py-1.5 rounded-lg text-xs font-medium transition-all flex items-center gap-2 cursor-pointer shrink-0 ${
                        isActive
                          ? 'bg-[#1C1917] text-white dark:bg-[#F5F5F4] dark:text-[#1C1917] shadow-xs'
                          : 'bg-white dark:bg-[#1E1B18] text-[#78716C] dark:text-[#A8A29E] hover:text-[#1C1917] dark:hover:text-white border border-[#EAE5DE] dark:border-[#2E2A25]'
                      }`}
                    >
                      <span>{day.charAt(0) + day.slice(1).toLowerCase()}</span>
                      <span className={`text-[10px] px-1.5 py-0.2 rounded-full font-mono font-semibold ${
                        isActive
                          ? 'bg-white/20 text-white dark:bg-black/15 dark:text-black'
                          : (count > 0 ? 'bg-[#C2410C]/15 text-[#C2410C]' : 'bg-[#EAE5DE]/60 dark:bg-[#2E2A25] text-[#78716C]')
                      }`}>
                        {count}
                      </span>
                    </button>
                  );
                })}
              </div>
            </div>

            {/* Active Tab Content Area: Class Cards List */}
            <div className="flex-1 min-h-0 w-full overflow-y-auto p-4 sm:p-6 bg-[#FAF8F5]/30 dark:bg-[#141210]/30">
              <div className="max-w-4xl mx-auto">
                <div className="flex items-center justify-between mb-4">
                  <div className="flex items-center gap-2">
                    <h4 className="font-serif text-base font-semibold text-[#1C1917] dark:text-[#F5F5F4]">
                      {activeDay.charAt(0) + activeDay.slice(1).toLowerCase()} Classes
                    </h4>
                    <span className="text-xs text-[#78716C] dark:text-[#A8A29E]">
                      ({activeDayClasses.length} class{activeDayClasses.length === 1 ? '' : 'es'})
                    </span>
                  </div>

                  {activeDayClasses.length > 0 && (
                    <button
                      type="button"
                      onClick={() => openAddClassModal(activeDay)}
                      className="text-xs text-[#C2410C] hover:underline flex items-center gap-1 font-medium cursor-pointer"
                    >
                      <Plus className="w-3.5 h-3.5" />
                      <span>Add another class</span>
                    </button>
                  )}
                </div>

                {activeDayClasses.length > 0 ? (
                  <div className="space-y-3">
                    {activeDayClasses.map((item) => {
                      const style = getSessionStyle(item.session_type);
                      const isLab = item.session_type === 'P' || Boolean(item.classroom_id && /^L\d{3}$/.test(item.classroom_id));
                      const slotDisplay = isLab ? `${item.slot_no}-${item.slot_no + 1}` : `${item.slot_no}`;

                      let timeStr = '';
                      const sOpt = SLOT_OPTIONS.find(s => s.no === item.slot_no);
                      if (item.start_time && item.end_time) {
                        const st = String(item.start_time).slice(0, 5);
                        let et = String(item.end_time).slice(0, 5);
                        if (isLab) {
                          const nextSlot = SLOT_OPTIONS.find(s => s.no === item.slot_no + 1);
                          if (nextSlot) {
                            et = nextSlot.time.split(' - ')[1];
                          }
                        }
                        timeStr = `${st} - ${et}`;
                      } else {
                        timeStr = isLab 
                          ? (sOpt?.labTime || `Slots ${item.slot_no}-${item.slot_no + 1}`) 
                          : (sOpt?.time || `Slot ${item.slot_no}`);
                      }

                      return (
                        <div
                          key={item.timetable_id}
                          className="p-4 rounded-xl border border-[#EAE5DE] dark:border-[#2E2A25] bg-white dark:bg-[#1E1B18] shadow-2xs hover:shadow-sm transition-all flex flex-col sm:flex-row sm:items-center justify-between gap-3 group"
                        >
                          {/* Left: Timing & Class Type */}
                          <div className="flex items-start sm:items-center gap-3">
                            <div className="w-12 h-10 rounded-lg bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE] dark:border-[#2E2A25] flex flex-col items-center justify-center shrink-0">
                              <span className="text-[9px] font-mono text-[#78716C] dark:text-[#A8A29E] leading-none uppercase">
                                {isLab ? 'Slots' : 'Slot'}
                              </span>
                              <span className="text-xs sm:text-sm font-bold font-mono text-[#1C1917] dark:text-[#F5F5F4] leading-tight">
                                {slotDisplay}
                              </span>
                            </div>

                            <div>
                              <div className="flex items-center gap-2 mb-1 flex-wrap">
                                <span className="font-mono text-xs text-[#78716C] dark:text-[#A8A29E] flex items-center gap-1 font-semibold">
                                  <Clock className="w-3 h-3 text-[#C2410C]" />
                                  {timeStr}
                                </span>
                                <span className={`text-[10px] px-2 py-0.5 rounded-md font-semibold border ${style.badge}`}>
                                  {style.label}
                                </span>
                                {item.status && (
                                  <span className="text-[10px] px-2 py-0.5 rounded-md font-medium bg-amber-500/15 text-amber-700 dark:text-amber-400 border border-amber-500/20">
                                    {item.status}
                                  </span>
                                )}
                              </div>

                              <div className="flex items-baseline gap-2">
                                <h5 className="font-serif text-sm font-bold text-[#1C1917] dark:text-[#F5F5F4]">
                                  {item.course_name || item.course_id}
                                </h5>
                                <span className="font-mono text-xs text-[#C2410C] font-semibold">
                                  ({item.course_id})
                                </span>
                              </div>
                            </div>
                          </div>

                          {/* Right: Room, Batch & Delete Action */}
                          <div className="flex items-center gap-4 sm:gap-6 self-end sm:self-center">
                            {/* Classroom */}
                            <div className="flex items-center gap-1.5 text-xs text-[#1C1917] dark:text-[#F5F5F4]">
                              <DoorOpen className="w-4 h-4 text-[#78716C] dark:text-[#A8A29E]" />
                              <div>
                                <div className="font-mono font-semibold">
                                  {item.classroom_id || 'TBD'}
                                </div>
                                {item.block && (
                                  <div className="text-[10px] text-[#78716C] dark:text-[#A8A29E]">
                                    {item.block}
                                  </div>
                                )}
                              </div>
                            </div>

                            {/* Batch or Group */}
                            {(item.batch_id || item.group_id) && (
                              <div className="flex items-center gap-1.5 text-xs text-[#1C1917] dark:text-[#F5F5F4]">
                                <Users className="w-4 h-4 text-[#78716C] dark:text-[#A8A29E]" />
                                <div>
                                  <div className="font-mono font-semibold">
                                    {item.batch_id || item.group_id}
                                  </div>
                                  <div className="text-[10px] text-[#78716C] dark:text-[#A8A29E]">
                                    {item.batch_id ? 'Batch' : 'Group'}
                                  </div>
                                </div>
                              </div>
                            )}

                            {/* Delete Button */}
                            <button
                              type="button"
                              onClick={(e) => handleDeleteClass(item.timetable_id, e)}
                              className="w-8 h-8 rounded-lg text-[#78716C] hover:text-red-600 hover:bg-red-50 dark:hover:bg-red-950/30 flex items-center justify-center transition-colors cursor-pointer"
                              title="Remove from timetable"
                            >
                              <Trash2 className="w-4 h-4" />
                            </button>
                          </div>
                        </div>
                      );
                    })}
                  </div>
                ) : (
                  /* Empty state for the active day */
                  <div className="p-8 text-center bg-white dark:bg-[#1E1B18] rounded-xl border border-[#EAE5DE] dark:border-[#2E2A25] space-y-3">
                    <div className="w-10 h-10 rounded-full bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE] dark:border-[#2E2A25] flex items-center justify-center mx-auto text-[#78716C]">
                      <Calendar className="w-5 h-5" />
                    </div>
                    <h5 className="font-serif text-sm font-semibold text-[#1C1917] dark:text-[#F5F5F4]">
                      No classes scheduled on {activeDay.charAt(0) + activeDay.slice(1).toLowerCase()}
                    </h5>
                    <p className="text-xs text-[#78716C] dark:text-[#A8A29E] max-w-xs mx-auto leading-relaxed">
                      You currently have no teaching duties booked for this day. You can add one below.
                    </p>
                    <button
                      type="button"
                      onClick={() => openAddClassModal(activeDay)}
                      className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-[#C2410C] hover:bg-[#9A3412] text-white text-xs font-medium transition-colors cursor-pointer shadow-2xs"
                    >
                      <Plus className="w-3.5 h-3.5" />
                      <span>Add Class on {activeDay.charAt(0) + activeDay.slice(1).toLowerCase()}</span>
                    </button>
                  </div>
                )}
              </div>
            </div>
          </div>
        ) : (
          /* Empty / Initial State */
          <div className="flex-1 flex flex-col items-center justify-center p-8 bg-white dark:bg-[#1E1B18] rounded-xl border border-[#EAE5DE] dark:border-[#2E2A25] text-center">
            <div className="w-12 h-12 rounded-xl bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE] dark:border-[#2E2A25] flex items-center justify-center mb-4 text-[#C2410C]">
              <GraduationCap className="w-6 h-6" />
            </div>
            <h3 className="font-serif text-lg font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1">
              {loading ? 'Fetching Teaching Schedule...' : 'No Faculty Selected'}
            </h3>
            <p className="text-xs text-[#78716C] dark:text-[#A8A29E] max-w-sm leading-relaxed mb-4">
              {loading 
                ? 'Please wait while we assemble your personal class timings and room assignments...'
                : 'Enter your faculty code on the left sidebar to view your classes organized in day-by-day tabs.'
              }
            </p>
          </div>
        )}
      </div>

      {/* Manual Class Addition Modal */}
      {isAddModalOpen && (
        <div className="fixed inset-0 z-50 bg-black/50 backdrop-blur-xs flex items-center justify-center p-4">
          <div className="bg-white dark:bg-[#1E1B18] border border-[#EAE5DE] dark:border-[#2E2A25] rounded-2xl w-full max-w-lg shadow-2xl overflow-hidden flex flex-col animate-in fade-in zoom-in-95 duration-150">
            {/* Modal Header */}
            <div className="px-5 py-4 border-b border-[#EAE5DE] dark:border-[#2E2A25] flex items-center justify-between">
              <div>
                <h3 className="font-serif text-base font-semibold text-[#1C1917] dark:text-[#F5F5F4]">
                  Add Class to Timetable
                </h3>
                <p className="text-xs text-[#78716C] dark:text-[#A8A29E]">
                  Scheduling class for faculty <span className="font-mono font-bold text-[#C2410C]">{selectedFaculty}</span>
                </p>
              </div>
              <button
                type="button"
                onClick={() => setIsAddModalOpen(false)}
                className="w-8 h-8 rounded-lg text-[#78716C] hover:text-[#1C1917] dark:hover:text-white flex items-center justify-center cursor-pointer"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            {/* Modal Form */}
            <form onSubmit={handleAddClassSubmit} className="p-5 space-y-4 overflow-y-auto max-h-[75vh]">
              {modalError && (
                <div className="p-3 bg-red-50 dark:bg-red-950/30 border border-red-200 dark:border-red-900 rounded-lg flex items-start gap-2 text-xs text-red-600 dark:text-red-400">
                  <AlertCircle className="w-4 h-4 shrink-0 mt-0.5" />
                  <span>{modalError}</span>
                </div>
              )}

              {/* Day and Slot selection */}
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="block text-[11px] font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1">
                    Day of Week *
                  </label>
                  <select
                    value={formData.day_of_week}
                    onChange={(e) => setFormData({ ...formData, day_of_week: e.target.value })}
                    className="w-full h-9 px-2.5 text-xs rounded-lg border border-[#EAE5DE] dark:border-[#2E2A25] bg-[#FAF8F5] dark:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4] focus:outline-none focus:ring-1 focus:ring-[#C2410C]"
                  >
                    {DAYS.map(d => (
                      <option key={d} value={d}>
                        {d.charAt(0) + d.slice(1).toLowerCase()}
                      </option>
                    ))}
                  </select>
                </div>

                <div>
                  <label className="block text-[11px] font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1">
                    Time Slot *
                  </label>
                  <select
                    value={formData.slot_no}
                    onChange={(e) => setFormData({ ...formData, slot_no: parseInt(e.target.value, 10) })}
                    className="w-full h-9 px-2.5 text-xs rounded-lg border border-[#EAE5DE] dark:border-[#2E2A25] bg-[#FAF8F5] dark:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4] focus:outline-none focus:ring-1 focus:ring-[#C2410C]"
                  >
                    {SLOT_OPTIONS.map(s => (
                      <option key={s.no} value={s.no}>
                        Slot {s.no} ({s.time})
                      </option>
                    ))}
                  </select>
                </div>
              </div>

              {/* Session Type */}
              <div>
                <label className="block text-[11px] font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1">
                  Session Type *
                </label>
                <div className="grid grid-cols-3 gap-2">
                  {[
                    { value: 'L', label: 'Lecture' },
                    { value: 'P', label: 'Practical (Lab)' },
                    { value: 'T', label: 'Tutorial' }
                  ].map(st => (
                    <button
                      key={st.value}
                      type="button"
                      onClick={() => setFormData({ ...formData, session_type: st.value })}
                      className={`h-8 rounded-lg text-xs font-medium transition-all flex items-center justify-center cursor-pointer border ${
                        formData.session_type === st.value
                          ? 'bg-[#1C1917] text-white dark:bg-[#F5F5F4] dark:text-[#1C1917] border-transparent shadow-xs'
                          : 'bg-[#FAF8F5] dark:bg-[#25221F] text-[#78716C] dark:text-[#A8A29E] border-[#EAE5DE] dark:border-[#2E2A25]'
                      }`}
                    >
                      {st.label}
                    </button>
                  ))}
                </div>
              </div>

              {/* Course Code & Name */}
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label className="block text-[11px] font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1">
                    Course Code *
                  </label>
                  <input
                    type="text"
                    value={formData.course_id}
                    onChange={(e) => setFormData({ ...formData, course_id: e.target.value.toUpperCase() })}
                    placeholder="e.g. UCS503, UES013"
                    required
                    className="w-full h-9 px-2.5 text-xs font-mono rounded-lg border border-[#EAE5DE] dark:border-[#2E2A25] bg-[#FAF8F5] dark:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4] focus:outline-none focus:ring-1 focus:ring-[#C2410C]"
                  />
                </div>

                <div>
                  <label className="block text-[11px] font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1">
                    Course Name (Optional)
                  </label>
                  <input
                    type="text"
                    value={formData.course_name}
                    onChange={(e) => setFormData({ ...formData, course_name: e.target.value })}
                    placeholder="e.g. Software Engineering"
                    className="w-full h-9 px-2.5 text-xs rounded-lg border border-[#EAE5DE] dark:border-[#2E2A25] bg-[#FAF8F5] dark:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4] focus:outline-none focus:ring-1 focus:ring-[#C2410C]"
                  />
                </div>
              </div>

              {/* Room and Batch/Group */}
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label className="block text-[11px] font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1">
                    Classroom / Room (Optional)
                  </label>
                  <input
                    type="text"
                    value={formData.classroom_id}
                    onChange={(e) => setFormData({ ...formData, classroom_id: e.target.value.toUpperCase() })}
                    placeholder="e.g. LP101, LT102, B105"
                    className="w-full h-9 px-2.5 text-xs font-mono rounded-lg border border-[#EAE5DE] dark:border-[#2E2A25] bg-[#FAF8F5] dark:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4] focus:outline-none focus:ring-1 focus:ring-[#C2410C]"
                  />
                </div>

                <div>
                  <label className="block text-[11px] font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1">
                    Batch / Group (Optional)
                  </label>
                  <input
                    type="text"
                    value={formData.batch_or_group}
                    onChange={(e) => setFormData({ ...formData, batch_or_group: e.target.value.toUpperCase() })}
                    placeholder="e.g. 1A1, 3C1A, 1X1B"
                    className="w-full h-9 px-2.5 text-xs font-mono rounded-lg border border-[#EAE5DE] dark:border-[#2E2A25] bg-[#FAF8F5] dark:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4] focus:outline-none focus:ring-1 focus:ring-[#C2410C]"
                  />
                </div>
              </div>

              {/* Status / Remarks */}
              <div>
                <label className="block text-[11px] font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1">
                  Status / Remarks (Optional)
                </label>
                <input
                  type="text"
                  value={formData.status}
                  onChange={(e) => setFormData({ ...formData, status: e.target.value })}
                  placeholder="e.g. Extra Class, Makeup Class, First Week"
                  className="w-full h-9 px-2.5 text-xs rounded-lg border border-[#EAE5DE] dark:border-[#2E2A25] bg-[#FAF8F5] dark:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4] focus:outline-none focus:ring-1 focus:ring-[#C2410C]"
                />
              </div>

              {/* Submit Buttons */}
              <div className="pt-2 flex items-center justify-end gap-2 border-t border-[#EAE5DE] dark:border-[#2E2A25]">
                <button
                  type="button"
                  onClick={() => setIsAddModalOpen(false)}
                  className="h-9 px-4 rounded-lg border border-[#EAE5DE] dark:border-[#2E2A25] text-xs font-medium text-[#78716C] hover:text-[#1C1917] dark:hover:text-white transition-colors cursor-pointer"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={modalLoading}
                  className="h-9 px-4 rounded-lg bg-[#C2410C] hover:bg-[#9A3412] text-white text-xs font-medium transition-colors disabled:opacity-50 cursor-pointer shadow-xs flex items-center gap-1.5"
                >
                  <Plus className="w-3.5 h-3.5" />
                  <span>{modalLoading ? 'Adding...' : 'Add Class'}</span>
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};

export default FacultyTimetable;
