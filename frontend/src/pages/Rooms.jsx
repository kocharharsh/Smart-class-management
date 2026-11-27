import React, { useState, useEffect } from 'react';
import { useLocation } from 'react-router-dom';
import { fetchFreeRooms, createBooking, fetchRoomSchedule } from '../api';
import { DoorOpen, Users, Building, Calendar, CheckCircle2, AlertCircle, X, CalendarCheck, Clock, Search, ChevronRight, ChevronLeft, RotateCcw } from 'lucide-react';
import GooeyInput from '../components/GooeyInput';

const ALLOWED_BLOCKS = [
  'B-Block',
  'C-Block',
  'D-Block',
  'E-Block',
  'F-Block',
  'G-Block',
  'L-Block',
  'CSED-Block',
  'LP-Block',
  'LT-Block',
  'T-Block'
];

const Rooms = () => {
  const location = useLocation();
  const [date, setDate] = useState(() => {
    // Default to today if weekday, or next Monday if weekend
    const now = new Date();
    const day = now.getDay();
    if (day === 0) now.setDate(now.getDate() + 1); // Sunday -> Monday
    else if (day === 6) now.setDate(now.getDate() + 2); // Saturday -> Monday
    const offset = now.getTimezoneOffset();
    now.setMinutes(now.getMinutes() - offset);
    return now.toISOString().split('T')[0];
  });
  const [slot, setSlot] = useState('3');
  const [minCapacity, setMinCapacity] = useState('');
  const [selectedBlock, setSelectedBlock] = useState('ALL');
  const [searchTerm, setSearchTerm] = useState('');
  const [rooms, setRooms] = useState([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [searched, setSearched] = useState(false);
  const [isInputCollapsed, setIsInputCollapsed] = useState(false);
  
  // Booking Modal State
  const [selectedRoom, setSelectedRoom] = useState(null);
  const [bookingLoading, setBookingLoading] = useState(false);
  const [bookingStatus, setBookingStatus] = useState({ type: '', message: '' });
  const [bookingData, setBookingData] = useState({
    faculty_code: '',
    reason: ''
  });

  // Room Schedule Modal State
  const [scheduleRoom, setScheduleRoom] = useState(null);
  const [roomSchedule, setRoomSchedule] = useState([]);
  const [scheduleLoading, setScheduleLoading] = useState(false);

  const slots = [
    { no: 1, time: '08:00 - 08:50' },
    { no: 2, time: '08:50 - 09:40' },
    { no: 3, time: '09:40 - 10:30' },
    { no: 4, time: '10:30 - 11:20' },
    { no: 5, time: '11:20 - 12:10' },
    { no: 6, time: '12:10 - 13:00' },
    { no: 7, time: '13:00 - 13:50' },
    { no: 8, time: '13:50 - 14:40' },
    { no: 9, time: '14:40 - 15:30' },
    { no: 10, time: '15:30 - 16:20' },
    { no: 11, time: '16:20 - 17:10' },
    { no: 12, time: '17:10 - 18:00' },
    { no: 13, time: '18:00 - 18:50' },
  ];

  const getDayOfWeek = (dateString) => {
    const days = ['SUNDAY', 'MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY', 'SATURDAY'];
    if (!dateString) return 'MONDAY';
    const parts = dateString.split('-').map(Number);
    if (parts.length === 3) {
      const d = new Date(parts[0], parts[1] - 1, parts[2]);
      return days[d.getDay()];
    }
    const d = new Date(dateString);
    return days[d.getDay()];
  };

  const handleViewSchedule = async (room) => {
    setScheduleRoom(room);
    setScheduleLoading(true);
    try {
      const data = await fetchRoomSchedule(room.classroom_id);
      setRoomSchedule(data);
    } catch (err) {
      console.error(err);
      setRoomSchedule([]);
    } finally {
      setScheduleLoading(false);
    }
  };

  const closeScheduleModal = () => {
    setScheduleRoom(null);
    setRoomSchedule([]);
  };

  useEffect(() => {
    if (location.state && location.state.targetDay && location.state.targetSlot) {
      const { targetDay, targetSlot } = location.state;
      
      const days = ['SUNDAY', 'MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY', 'SATURDAY'];
      const targetIdx = days.indexOf(targetDay);
      const today = new Date();
      const currentIdx = today.getDay();
      
      let daysUntil = targetIdx - currentIdx;
      if (daysUntil <= 0) {
        daysUntil += 7; // Get the next occurrence
      }
      
      const targetDate = new Date(today);
      targetDate.setDate(today.getDate() + daysUntil);
      
      // Handle local timezone offset to avoid getting the wrong date string
      const offset = targetDate.getTimezoneOffset();
      targetDate.setMinutes(targetDate.getMinutes() - offset);
      const formattedDate = targetDate.toISOString().split('T')[0];
      
      setDate(formattedDate);
      setSlot(targetSlot.toString());
      
      setSearched(true);
      setLoading(true);
      fetchFreeRooms(targetDay, targetSlot.toString(), formattedDate)
        .then(data => {
          setRooms(data);
        })
        .catch(err => setError(err.message))
        .finally(() => setLoading(false));
        
      window.history.replaceState({}, document.title);
    }
  }, [location.state]);

  const handleFetch = async () => {
    if (!date) {
      setError('Please select a date');
      return;
    }
    
    setLoading(true);
    setError('');
    setSearched(true);
    try {
      const dayOfWeek = getDayOfWeek(date);
      const blockQuery = selectedBlock !== 'ALL' ? selectedBlock : null;
      const data = await fetchFreeRooms(dayOfWeek, slot, date, blockQuery);
      
      const filteredData = data.filter(room => {
        // Enforce allowed blocks only (F, E, B, C, D, LT, LP, L/CSED, TAN)
        const isAllowed = room.block && ALLOWED_BLOCKS.some(b => b.toUpperCase() === room.block.toUpperCase());
        if (!isAllowed) return false;

        // Min capacity check
        if (minCapacity && (room.capacity === null || room.capacity < parseInt(minCapacity, 10))) {
          return false;
        }

        // Specific block filter
        if (selectedBlock !== 'ALL') {
          if (selectedBlock === 'L-Block') {
            return room.block.toUpperCase() === 'L-BLOCK' || room.block.toUpperCase() === 'CSED-BLOCK';
          }
          return room.block.toUpperCase() === selectedBlock.toUpperCase();
        }

        return true;
      });
        
      setRooms(filteredData);
      if (filteredData.length > 0) {
        setIsInputCollapsed(true);
      }
    } catch (err) {
      setError(err.message || 'Failed to fetch free rooms');
      setRooms([]);
    } finally {
      setLoading(false);
    }
  };

  const openBookingModal = (room) => {
    setSelectedRoom(room);
    setBookingStatus({ type: '', message: '' });
    setBookingData({ faculty_code: '', reason: '' });
  };

  const closeBookingModal = () => {
    if (!bookingLoading) {
      setSelectedRoom(null);
    }
  };

  const handleBook = async (e) => {
    e.preventDefault();
    setBookingLoading(true);
    setBookingStatus({ type: '', message: '' });

    const selectedSlotObj = slots.find(s => s.no === parseInt(slot));
    const times = selectedSlotObj.time.split(' - ');
    
    const payload = {
      faculty_code: bookingData.faculty_code || null,
      classroom_id: selectedRoom.classroom_id,
      booking_date: date,
      start_time: `${times[0]}:00`,
      end_time: `${times[1]}:00`,
      reason: bookingData.reason
    };

    try {
      const response = await createBooking(payload);
      setBookingStatus({ type: 'success', message: response.message || 'Booking successful!' });
      
      setTimeout(() => {
        closeBookingModal();
        setRooms(rooms.filter(r => r.classroom_id !== selectedRoom.classroom_id));
      }, 2000);
    } catch (err) {
      setBookingStatus({ type: 'error', message: err.message || 'Booking failed due to a conflict.' });
    } finally {
      setBookingLoading(false);
    }
  };

  return (
    <div className="h-full w-full flex flex-row gap-2 overflow-hidden overflow-x-hidden relative">
      {/* Left Input Tab adjacent to sidebar */}
      {isInputCollapsed && searched && rooms.length > 0 ? (
        <div 
          onClick={() => setIsInputCollapsed(false)}
          className="w-10 sm:w-11 shrink-0 h-full bg-white dark:bg-[#1E1B18] rounded-2xl border border-[#EAE5DE] dark:border-[#2E2A25] shadow-xs flex flex-col items-center justify-between py-3 cursor-pointer hover:border-[#C2410C]/60 hover:shadow-md transition-all group select-none"
          title="Click to change room search parameters"
        >
          <div className="p-1.5 rounded-lg bg-[#FAF8F5] dark:bg-[#25221F] text-[#C2410C] group-hover:scale-110 transition-transform">
            <DoorOpen className="w-4 h-4" />
          </div>

          <div className="flex-1 flex items-center justify-center py-2">
            <span className="font-serif font-bold text-xs tracking-wider text-[#1C1917] dark:text-[#F5F5F4] [writing-mode:vertical-rl] rotate-180 uppercase truncate max-h-48">
              P{slot} • {selectedBlock}
            </span>
          </div>

          <div className="flex flex-col items-center gap-1.5">
            <span className="text-[9px] font-sans text-[#78716C] dark:text-[#A8A29E] [writing-mode:vertical-rl] rotate-180">
              Edit
            </span>
            <ChevronRight className="w-3.5 h-3.5 text-[#78716C] dark:text-[#A8A29E] group-hover:translate-x-0.5 group-hover:text-[#C2410C] transition-all" />
          </div>
        </div>
      ) : (
        <div className="w-72 sm:w-80 shrink-0 h-full bg-white dark:bg-[#1E1B18] rounded-2xl border border-[#EAE5DE] dark:border-[#2E2A25] shadow-[0_4px_20px_rgba(0,0,0,0.03)] p-3.5 flex flex-col justify-between overflow-x-hidden overflow-y-auto animate-in fade-in slide-in-from-left duration-200 z-10 space-y-3">
          {/* Header */}
          <div className="flex items-center justify-between pb-2 border-b border-[#EAE5DE] dark:border-[#2E2A25]">
            <h2 className="font-serif text-sm font-semibold tracking-tight text-[#1C1917] dark:text-[#F5F5F4] flex items-center gap-2">
              <DoorOpen className="w-4 h-4 text-[#C2410C]" />
              Find & Book Rooms
            </h2>
            <div className="flex items-center gap-1">
              {searched && rooms.length > 0 && (
                <button
                  type="button"
                  onClick={() => setIsInputCollapsed(true)}
                  className="p-1 text-[#78716C] dark:text-[#A8A29E] hover:text-[#1C1917] dark:hover:text-[#F5F5F4] rounded-lg hover:bg-[#FAF8F5] dark:hover:bg-[#25221F] transition-colors cursor-pointer"
                  title="Collapse Tab"
                >
                  <ChevronLeft className="w-4 h-4" />
                </button>
              )}
            </div>
          </div>

          {/* Form */}
          <div className="space-y-3 flex-1 overflow-y-auto pr-1">
            <div>
              <label className="block text-xs font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1 font-sans">Date</label>
              <input 
                type="date" 
                value={date}
                onChange={(e) => setDate(e.target.value)}
                className="w-full px-3 py-1.5 text-xs font-sans border border-[#EAE5DE] dark:border-[#2E2A25] rounded-xl focus:ring-2 focus:ring-[#C2410C]/20 focus:border-[#C2410C] outline-none transition-all bg-white dark:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4]"
              />
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1 font-sans">Period / Slot</label>
              <select 
                value={slot}
                onChange={(e) => setSlot(e.target.value)}
                className="w-full px-3 py-1.5 text-xs font-sans border border-[#EAE5DE] dark:border-[#2E2A25] rounded-xl focus:ring-2 focus:ring-[#C2410C]/20 focus:border-[#C2410C] outline-none transition-all bg-white dark:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4]"
              >
                {slots.map(s => <option key={s.no} value={s.no}>Slot {s.no} ({s.time})</option>)}
              </select>
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1 font-sans">Academic Block</label>
              <select 
                value={selectedBlock}
                onChange={(e) => setSelectedBlock(e.target.value)}
                className="w-full px-3 py-1.5 text-xs font-sans border border-[#EAE5DE] dark:border-[#2E2A25] rounded-xl focus:ring-2 focus:ring-[#C2410C]/20 focus:border-[#C2410C] outline-none transition-all bg-white dark:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4]"
              >
                <option value="ALL">All Academic Blocks</option>
                <option value="B-Block">B-Block</option>
                <option value="C-Block">C-Block</option>
                <option value="D-Block">D-Block</option>
                <option value="E-Block">E-Block</option>
                <option value="F-Block">F-Block</option>
                <option value="G-Block">G-Block</option>
                <option value="L-Block">L-Block (CSED)</option>
                <option value="LP-Block">LP-Block</option>
                <option value="LT-Block">LT-Block</option>
                <option value="T-Block">T-Block (TAN)</option>
              </select>
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1 font-sans">Min Capacity</label>
              <GooeyInput 
                type="number" 
                value={minCapacity}
                onChange={(e) => setMinCapacity(e.target.value)}
                placeholder="e.g. 60"
                inputClassName="py-1.5 text-xs"
              />
            </div>

            <button 
              onClick={handleFetch}
              className="w-full py-2 bg-[#C2410C] text-white font-sans font-medium text-xs rounded-lg hover:bg-[#9A3412] active:scale-[0.98] transition-all shadow-[0_2px_8px_rgba(194,65,12,0.2)] cursor-pointer"
            >
              Find Rooms
            </button>

            {error && (
              <div className="p-2.5 bg-red-50 dark:bg-red-950/40 text-[#B91C1C] dark:text-red-400 text-xs rounded-xl border border-red-200/60 dark:border-red-900/50 font-sans">
                {error}
              </div>
            )}
          </div>
        </div>
      )}

      {/* Right Side Results Display */}
      <div className="flex-1 min-w-0 h-full flex flex-col bg-white dark:bg-[#1E1B18] rounded-2xl border border-[#EAE5DE] dark:border-[#2E2A25] shadow-xs overflow-hidden">
        {loading ? (
          <div className="flex-1 flex items-center justify-center">
            <div className="w-8 h-8 border-3 border-[#C2410C]/20 border-t-[#C2410C] rounded-full animate-spin"></div>
          </div>
        ) : searched && rooms.length > 0 ? (
          <div className="flex-1 min-h-0 flex flex-col overflow-hidden">
            {/* Header / Filter Toolbar */}
            <div className="h-9 px-3 border-b border-[#EAE5DE] dark:border-[#2E2A25] flex items-center justify-between shrink-0 bg-[#FAF8F5]/60 dark:bg-[#25221F]/60 text-xs">
              <div className="text-[11px] font-sans font-medium text-[#78716C] dark:text-[#A8A29E]">
                Showing {rooms.filter(r => !searchTerm.trim() || r.classroom_id.toUpperCase().includes(searchTerm.trim().toUpperCase()) || (r.block && r.block.toUpperCase().includes(searchTerm.trim().toUpperCase()))).length} of {rooms.length} available classrooms on {getDayOfWeek(date)} (Slot {slot})
              </div>
              <div className="w-48 sm:w-56">
                <GooeyInput 
                  type="text"
                  placeholder="Filter room or block..."
                  value={searchTerm}
                  onChange={(e) => setSearchTerm(e.target.value)}
                  icon={Search}
                  inputClassName="py-1 text-xs"
                />
              </div>
            </div>

            {/* Room cards grid */}
            <div className="flex-1 min-h-0 overflow-y-auto p-3">
              <div className="grid gap-3 sm:grid-cols-2 md:grid-cols-3 xl:grid-cols-4">
                {rooms
                  .filter(r => !searchTerm.trim() || r.classroom_id.toUpperCase().includes(searchTerm.trim().toUpperCase()) || (r.block && r.block.toUpperCase().includes(searchTerm.trim().toUpperCase())))
                  .map((room, idx) => (
                  <div key={idx} className="bg-[#FAF8F5]/60 dark:bg-[#25221F]/60 rounded-xl p-3 border border-[#EAE5DE] dark:border-[#2E2A25] hover:border-[#C2410C]/40 transition-all group flex flex-col justify-between">
                    <div>
                      <div className="flex justify-between items-start mb-2">
                        <div className="bg-[#C2410C]/10 text-[#C2410C] dark:text-[#FB923C] text-sm font-serif font-bold px-2 py-0.5 rounded-md border border-[#C2410C]/20">
                          {room.classroom_id}
                        </div>
                        <span className="text-[10px] font-sans font-medium px-2 py-0.5 bg-white dark:bg-[#1E1B18] text-[#1C1917] dark:text-[#F5F5F4] rounded-md border border-[#EAE5DE] dark:border-[#2E2A25]">
                          Available
                        </span>
                      </div>
                      <div className="space-y-1 mb-3 text-[11px] font-sans text-[#78716C] dark:text-[#A8A29E]">
                        <div className="flex items-center">
                          <Building className="w-3.5 h-3.5 mr-1.5" />
                          Block: <span className="font-medium ml-1 text-[#1C1917] dark:text-[#F5F5F4]">{room.block || 'N/A'}</span>
                        </div>
                        <div className="flex items-center">
                          <Users className="w-3.5 h-3.5 mr-1.5" />
                          Capacity: <span className="font-medium ml-1 text-[#1C1917] dark:text-[#F5F5F4]">{room.capacity ? `${room.capacity} seats` : 'N/A'}</span>
                        </div>
                      </div>
                    </div>

                    <button
                      onClick={() => openBookingModal(room)}
                      className="w-full py-1.5 text-xs font-sans font-medium bg-[#C2410C] hover:bg-[#9A3412] text-white rounded-lg transition-colors cursor-pointer flex items-center justify-center gap-1.5 shadow-2xs"
                    >
                      <CalendarCheck className="w-3.5 h-3.5" />
                      Book Classroom
                    </button>
                  </div>
                ))}
              </div>
            </div>
          </div>
        ) : (
          <div className="flex-1 flex flex-col items-center justify-center p-8 text-center select-none">
            <div className="w-12 h-12 rounded-2xl bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE] dark:border-[#2E2A25] flex items-center justify-center text-[#C2410C] mb-3 shadow-xs">
              <DoorOpen className="w-6 h-6" />
            </div>
            <h3 className="font-serif text-lg font-medium text-[#1C1917] dark:text-[#F5F5F4]">
              Find & Reserve Free Classrooms
            </h3>
            <p className="font-sans text-xs text-[#78716C] dark:text-[#A8A29E] max-w-sm mt-1">
              Select date, period slot, and academic block on the left tab to search and book free classrooms.
            </p>
          </div>
        )}
      </div>

      {/* Booking Modal */}
      {selectedRoom && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/50 backdrop-blur-xs animate-in fade-in duration-200">
          <div className="bg-white dark:bg-[#1E1B18] border border-[#EAE5DE] dark:border-[#2E2A25] rounded-2xl shadow-xl w-full max-w-md overflow-hidden animate-in zoom-in-95 duration-200">
            <div className="px-6 py-4 border-b border-[#EAE5DE] dark:border-[#2E2A25] flex justify-between items-center bg-[#FAF8F5] dark:bg-[#25221F]">
              <h3 className="font-serif text-lg font-medium tracking-tight text-[#1C1917] dark:text-[#F5F5F4] flex items-center">
                <CalendarCheck className="w-5 h-5 mr-2 text-[#C2410C]" />
                Confirm Booking
              </h3>
              <button onClick={closeBookingModal} className="p-2 text-[#78716C] hover:text-[#1C1917] dark:hover:text-[#F5F5F4] rounded-lg hover:bg-black/5 dark:hover:bg-white/5 transition-colors">
                <X className="w-5 h-5" />
              </button>
            </div>
            
            <div className="p-6">
              <div className="mb-6 p-4 bg-[#FAF8F5] dark:bg-[#25221F] rounded-xl border border-[#EAE5DE] dark:border-[#2E2A25] text-xs font-sans">
                <div className="grid grid-cols-2 gap-y-2">
                  <div className="text-[#78716C] dark:text-[#A8A29E]">Room:</div>
                  <div className="font-serif font-medium text-[#1C1917] dark:text-[#F5F5F4]">{selectedRoom.classroom_id}</div>
                  <div className="text-[#78716C] dark:text-[#A8A29E]">Date:</div>
                  <div className="font-medium text-[#1C1917] dark:text-[#F5F5F4]">{date}</div>
                  <div className="text-[#78716C] dark:text-[#A8A29E]">Time:</div>
                  <div className="font-medium text-[#1C1917] dark:text-[#F5F5F4]">{slots.find(s => s.no === parseInt(slot)).time}</div>
                </div>
              </div>

              {bookingStatus.message && (
                <div className={`p-4 mb-6 rounded-xl border flex items-start text-xs font-sans ${
                  bookingStatus.type === 'success' 
                    ? 'bg-emerald-50 dark:bg-emerald-950/40 border-emerald-200 dark:border-emerald-800 text-[#0D5C46] dark:text-[#34D399]' 
                    : 'bg-red-50 dark:bg-red-950/40 border-red-200 dark:border-red-800 text-[#B91C1C] dark:text-red-400'
                }`}>
                  {bookingStatus.type === 'success' ? (
                    <CheckCircle2 className="w-4 h-4 mr-2 flex-shrink-0 mt-0.5" />
                  ) : (
                    <AlertCircle className="w-4 h-4 mr-2 flex-shrink-0 mt-0.5" />
                  )}
                  <div className="font-medium">
                    {bookingStatus.message}
                  </div>
                </div>
              )}

              <form onSubmit={handleBook} className="space-y-4">
                <div>
                  <label className="block text-xs font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1 font-sans">Faculty Code (Optional)</label>
                  <input 
                    type="text" 
                    value={bookingData.faculty_code}
                    onChange={(e) => setBookingData({...bookingData, faculty_code: e.target.value})}
                    placeholder="e.g. F001 (Leave blank if none)"
                    className="w-full px-3.5 py-2 text-xs font-sans border border-[#EAE5DE] dark:border-[#2E2A25] rounded-xl focus:ring-2 focus:ring-[#C2410C]/20 focus:border-[#C2410C] outline-none transition-all bg-white dark:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4] placeholder:text-[#78716C]/60"
                  />
                </div>
                <div>
                  <label className="block text-xs font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1 font-sans">Reason (Optional)</label>
                  <textarea 
                    value={bookingData.reason}
                    onChange={(e) => setBookingData({...bookingData, reason: e.target.value})}
                    rows="2"
                    placeholder="Why are you booking this room?"
                    className="w-full px-3.5 py-2 text-xs font-sans border border-[#EAE5DE] dark:border-[#2E2A25] rounded-xl focus:ring-2 focus:ring-[#C2410C]/20 focus:border-[#C2410C] outline-none transition-all bg-white dark:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4] placeholder:text-[#78716C]/60 resize-none"
                  ></textarea>
                </div>
                
                <div className="pt-2">
                  <button 
                    type="submit" 
                    disabled={bookingLoading || bookingStatus.type === 'success'}
                    className={`w-full py-2.5 rounded-lg font-sans font-medium text-xs text-white shadow-xs transition-all ${
                      bookingLoading || bookingStatus.type === 'success'
                        ? 'bg-[#C2410C]/40 cursor-not-allowed' 
                        : 'bg-[#C2410C] hover:bg-[#9A3412] active:scale-[0.98] cursor-pointer'
                    }`}
                  >
                    {bookingLoading ? 'Processing...' : 'Confirm Booking'}
                  </button>
                </div>
              </form>
            </div>
          </div>
        </div>
      )}

      {/* Room Schedule Modal */}
      {scheduleRoom && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/50 backdrop-blur-xs animate-in fade-in duration-200">
          <div className="bg-white dark:bg-[#1E1B18] border border-[#EAE5DE] dark:border-[#2E2A25] rounded-2xl shadow-xl w-full max-w-3xl overflow-hidden animate-in zoom-in-95 duration-200 max-h-[85vh] flex flex-col">
            <div className="px-6 py-4 border-b border-[#EAE5DE] dark:border-[#2E2A25] flex justify-between items-center bg-[#FAF8F5] dark:bg-[#25221F]">
              <div>
                <h3 className="font-serif text-lg font-medium tracking-tight text-[#1C1917] dark:text-[#F5F5F4] flex items-center">
                  <Calendar className="w-5 h-5 mr-2 text-[#C2410C]" />
                  Weekly Schedule – Room {scheduleRoom.classroom_id}
                </h3>
                <p className="font-sans text-xs text-[#78716C] dark:text-[#A8A29E] mt-0.5">
                  Block: {scheduleRoom.block || 'N/A'} • Capacity: {scheduleRoom.capacity || 60} seats
                </p>
              </div>
              <button onClick={closeScheduleModal} className="p-2 text-[#78716C] hover:text-[#1C1917] dark:hover:text-[#F5F5F4] rounded-lg hover:bg-black/5 dark:hover:bg-white/5 transition-colors">
                <X className="w-5 h-5" />
              </button>
            </div>

            <div className="p-6 overflow-y-auto flex-1">
              {scheduleLoading && (
                <div className="flex justify-center py-12">
                  <div className="w-8 h-8 border-4 border-[#C2410C]/20 border-t-[#C2410C] rounded-full animate-spin"></div>
                </div>
              )}

              {!scheduleLoading && roomSchedule.length === 0 && (
                <div className="text-center py-12 bg-[#FAF8F5] dark:bg-[#25221F] rounded-xl border border-dashed border-[#EAE5DE] dark:border-[#2E2A25]">
                  <Clock className="w-8 h-8 mx-auto text-[#78716C] dark:text-[#A8A29E] mb-2" />
                  <p className="font-serif text-base font-medium text-[#1C1917] dark:text-[#F5F5F4]">No scheduled classes in this room</p>
                  <p className="font-sans text-xs text-[#78716C] dark:text-[#A8A29E] mt-1">This room is completely open for booking across all slots.</p>
                </div>
              )}

              {!scheduleLoading && roomSchedule.length > 0 && (
                <div className="space-y-4">
                  <div className="text-xs font-sans font-semibold uppercase tracking-wider text-[#78716C] dark:text-[#A8A29E] mb-2">
                    {roomSchedule.length} Weekly Classes Scheduled
                  </div>
                  <div className="overflow-x-auto rounded-xl border border-[#EAE5DE] dark:border-[#2E2A25] shadow-xs">
                    <table className="w-full text-left text-xs font-sans">
                      <thead className="bg-[#FAF8F5] dark:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4] font-medium border-b border-[#EAE5DE] dark:border-[#2E2A25]">
                        <tr>
                          <th className="py-2.5 px-3">Day</th>
                          <th className="py-2.5 px-3">Slot</th>
                          <th className="py-2.5 px-3">Time</th>
                          <th className="py-2.5 px-3">Course</th>
                          <th className="py-2.5 px-3">Type</th>
                          <th className="py-2.5 px-3">Entity</th>
                          <th className="py-2.5 px-3">Instructor</th>
                        </tr>
                      </thead>
                      <tbody className="divide-y divide-[#EAE5DE]/60 dark:divide-[#2E2A25] text-[#1C1917] dark:text-[#F5F5F4]">
                        {roomSchedule.map((s, sIdx) => (
                          <tr key={sIdx} className="hover:bg-[#FAF8F5]/60 dark:hover:bg-[#25221F]/60 transition-colors">
                            <td className="py-2 px-3 font-semibold text-[#1C1917] dark:text-[#F5F5F4]">{s.day_of_week}</td>
                            <td className="py-2 px-3 text-[#C2410C] font-bold">Slot {s.slot_no}</td>
                            <td className="py-2 px-3 text-xs text-[#78716C] dark:text-[#A8A29E]">{s.start_time?.slice(0, 5)} - {s.end_time?.slice(0, 5)}</td>
                            <td className="py-2 px-3">
                              <span className="font-serif font-medium">{s.course_id}</span>
                              {s.course_name && <span className="block text-[11px] text-[#78716C] dark:text-[#A8A29E] truncate max-w-[180px]">{s.course_name}</span>}
                            </td>
                            <td className="py-2 px-3">
                              <span className={`inline-block px-2 py-0.5 text-[10px] font-medium rounded ${
                                s.session_type === 'L' ? 'bg-[#C2410C]/10 text-[#C2410C]' :
                                s.session_type === 'T' ? 'bg-amber-100/60 dark:bg-amber-950/40 text-[#B45309] dark:text-amber-300' :
                                'bg-emerald-100/60 dark:bg-emerald-950/40 text-[#0D5C46] dark:text-[#34D399]'
                              }`}>
                                {s.session_type === 'L' ? 'Lecture' : s.session_type === 'T' ? 'Tutorial' : 'Practical'}
                              </span>
                            </td>
                            <td className="py-2 px-3 font-mono text-xs">{s.batch_id || s.group_id || 'ALL'}</td>
                            <td className="py-2 px-3 text-xs text-[#78716C] dark:text-[#A8A29E]">{s.faculty_code || '—'}</td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                </div>
              )}
            </div>

            <div className="px-6 py-3 border-t border-[#EAE5DE] dark:border-[#2E2A25] bg-[#FAF8F5] dark:bg-[#25221F] flex justify-end">
              <button 
                onClick={closeScheduleModal}
                className="px-4 py-2 bg-white dark:bg-[#1E1B18] hover:border-[#C2410C] border border-[#EAE5DE] dark:border-[#2E2A25] text-[#1C1917] dark:text-[#F5F5F4] text-xs font-sans font-medium rounded-lg transition-colors cursor-pointer"
              >
                Close
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export default Rooms;
