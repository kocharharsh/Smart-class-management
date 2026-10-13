import React, { useState, useEffect } from 'react';
import { useLocation } from 'react-router-dom';
import { fetchFreeRooms, createBooking } from '../api';
import { DoorOpen, Users, Building, Calendar, CheckCircle2, AlertCircle, X, CalendarCheck } from 'lucide-react';

const Rooms = () => {
  const location = useLocation();
  const [date, setDate] = useState('');
  const [slot, setSlot] = useState('1');
  const [minCapacity, setMinCapacity] = useState('');
  const [rooms, setRooms] = useState([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [searched, setSearched] = useState(false);
  
  // Booking Modal State
  const [selectedRoom, setSelectedRoom] = useState(null);
  const [bookingLoading, setBookingLoading] = useState(false);
  const [bookingStatus, setBookingStatus] = useState({ type: '', message: '' });
  const [bookingData, setBookingData] = useState({
    faculty_code: '',
    reason: ''
  });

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
  ];

  const getDayOfWeek = (dateString) => {
    const days = ['SUNDAY', 'MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY', 'SATURDAY'];
    const d = new Date(dateString);
    return days[d.getDay()];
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
      fetchFreeRooms(targetDay, targetSlot.toString())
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
      const data = await fetchFreeRooms(dayOfWeek, slot);
      
      const filteredData = minCapacity 
        ? data.filter(room => room.capacity !== null && room.capacity >= parseInt(minCapacity))
        : data;
        
      setRooms(filteredData);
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
    <div className="space-y-6 animate-in fade-in duration-500 max-w-5xl mx-auto relative">
      <div className="bg-white p-6 rounded-2xl shadow-sm border border-gray-100">
        <h2 className="text-2xl font-bold text-gray-900 mb-6 flex items-center">
          <DoorOpen className="w-6 h-6 mr-2 text-indigo-600" />
          Find & Book Rooms
        </h2>
        
        <div className="grid grid-cols-1 md:grid-cols-4 gap-4 items-end">
          <div>
            <label className="block text-sm font-medium text-gray-700 mb-1">Date</label>
            <input 
              type="date" 
              value={date}
              onChange={(e) => setDate(e.target.value)}
              className="w-full px-4 py-2 border border-gray-200 rounded-xl focus:ring-2 focus:ring-indigo-500 focus:border-indigo-500 outline-none transition-all bg-white"
            />
          </div>
          <div>
            <label className="block text-sm font-medium text-gray-700 mb-1">Slot Number</label>
            <select 
              value={slot}
              onChange={(e) => setSlot(e.target.value)}
              className="w-full px-4 py-2 border border-gray-200 rounded-xl focus:ring-2 focus:ring-indigo-500 focus:border-indigo-500 outline-none transition-all bg-white"
            >
              {slots.map(s => <option key={s.no} value={s.no}>Slot {s.no} ({s.time})</option>)}
            </select>
          </div>
          <div>
            <label className="block text-sm font-medium text-gray-700 mb-1">Min Capacity</label>
            <input 
              type="number" 
              value={minCapacity}
              onChange={(e) => setMinCapacity(e.target.value)}
              placeholder="e.g. 60"
              className="w-full px-4 py-2 border border-gray-200 rounded-xl focus:ring-2 focus:ring-indigo-500 focus:border-indigo-500 outline-none transition-all bg-white"
            />
          </div>
          <button 
            onClick={handleFetch}
            className="px-6 py-2 bg-indigo-600 text-white font-medium rounded-xl hover:bg-indigo-700 active:scale-95 transition-all shadow-sm hover:shadow-md"
          >
            Find Rooms
          </button>
        </div>
        {error && <div className="mt-4 p-3 bg-red-50 text-red-600 text-sm rounded-lg border border-red-100">{error}</div>}
      </div>

      {loading && (
        <div className="flex justify-center py-20">
          <div className="w-8 h-8 border-4 border-indigo-200 border-t-indigo-600 rounded-full animate-spin"></div>
        </div>
      )}

      {!loading && searched && rooms.length > 0 && (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {rooms.map((room, idx) => (
            <div key={idx} className="bg-white rounded-2xl p-5 shadow-sm border border-gray-100 hover:shadow-md hover:border-indigo-200 transition-all group flex flex-col justify-between">
              <div>
                <div className="flex justify-between items-start mb-4">
                  <div className="bg-indigo-50 text-indigo-700 text-lg font-bold px-3 py-1.5 rounded-lg">
                    {room.classroom_id}
                  </div>
                  <span className="text-xs font-medium px-2 py-1 bg-green-50 text-green-700 rounded-full border border-green-100">
                    Available
                  </span>
                </div>
                <div className="space-y-2 mb-6">
                  <div className="flex items-center text-sm text-gray-600">
                    <Building className="w-4 h-4 mr-2 text-gray-400" />
                    Block: <span className="font-medium ml-1 text-gray-900">{room.block || 'N/A'}</span>
                  </div>
                  <div className="flex items-center text-sm text-gray-600">
                    <Users className="w-4 h-4 mr-2 text-gray-400" />
                    Capacity: <span className="font-medium ml-1 text-gray-900">{room.capacity ? `${room.capacity} seats` : 'N/A'}</span>
                  </div>
                </div>
              </div>
              <button 
                onClick={() => openBookingModal(room)}
                className="w-full py-2 bg-indigo-50 text-indigo-700 font-medium rounded-xl hover:bg-indigo-600 hover:text-white transition-colors"
              >
                Book this Room
              </button>
            </div>
          ))}
        </div>
      )}

      {!loading && searched && rooms.length === 0 && !error && (
        <div className="bg-white p-10 rounded-2xl shadow-sm border border-gray-100 text-center">
          <p className="text-gray-500">No rooms available matching your criteria.</p>
        </div>
      )}

      {/* Booking Modal */}
      {selectedRoom && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/40 backdrop-blur-sm animate-in fade-in duration-200">
          <div className="bg-white rounded-2xl shadow-xl w-full max-w-md overflow-hidden animate-in zoom-in-95 duration-200">
            <div className="px-6 py-4 border-b border-gray-100 flex justify-between items-center bg-gray-50/50">
              <h3 className="text-lg font-bold text-gray-900 flex items-center">
                <CalendarCheck className="w-5 h-5 mr-2 text-indigo-600" />
                Confirm Booking
              </h3>
              <button onClick={closeBookingModal} className="p-2 text-gray-400 hover:text-gray-600 rounded-full hover:bg-gray-100 transition-colors">
                <X className="w-5 h-5" />
              </button>
            </div>
            
            <div className="p-6">
              <div className="mb-6 p-4 bg-indigo-50 rounded-xl border border-indigo-100 text-sm">
                <div className="grid grid-cols-2 gap-y-2">
                  <div className="text-gray-500">Room:</div>
                  <div className="font-bold text-indigo-900">{selectedRoom.classroom_id}</div>
                  <div className="text-gray-500">Date:</div>
                  <div className="font-medium text-gray-900">{date}</div>
                  <div className="text-gray-500">Time:</div>
                  <div className="font-medium text-gray-900">{slots.find(s => s.no === parseInt(slot)).time}</div>
                </div>
              </div>

              {bookingStatus.message && (
                <div className={`p-4 mb-6 rounded-xl border flex items-start ${
                  bookingStatus.type === 'success' 
                    ? 'bg-emerald-50 border-emerald-200 text-emerald-800' 
                    : 'bg-red-50 border-red-200 text-red-800'
                }`}>
                  {bookingStatus.type === 'success' ? (
                    <CheckCircle2 className="w-5 h-5 mr-3 flex-shrink-0 mt-0.5" />
                  ) : (
                    <AlertCircle className="w-5 h-5 mr-3 flex-shrink-0 mt-0.5" />
                  )}
                  <div className="text-sm font-medium mt-0.5">
                    {bookingStatus.message}
                  </div>
                </div>
              )}

              <form onSubmit={handleBook} className="space-y-4">
                <div>
                  <label className="block text-sm font-medium text-gray-700 mb-1">Faculty Code (Optional)</label>
                  <input 
                    type="text" 
                    value={bookingData.faculty_code}
                    onChange={(e) => setBookingData({...bookingData, faculty_code: e.target.value})}
                    placeholder="e.g. F001 (Leave blank if none)"
                    className="w-full px-4 py-2 border border-gray-200 rounded-xl focus:ring-2 focus:ring-indigo-500 focus:border-indigo-500 outline-none transition-all bg-white"
                  />
                </div>
                <div>
                  <label className="block text-sm font-medium text-gray-700 mb-1">Reason (Optional)</label>
                  <textarea 
                    value={bookingData.reason}
                    onChange={(e) => setBookingData({...bookingData, reason: e.target.value})}
                    rows="2"
                    placeholder="Why are you booking this room?"
                    className="w-full px-4 py-2 border border-gray-200 rounded-xl focus:ring-2 focus:ring-indigo-500 focus:border-indigo-500 outline-none transition-all bg-white resize-none"
                  ></textarea>
                </div>
                
                <div className="pt-2">
                  <button 
                    type="submit" 
                    disabled={bookingLoading || bookingStatus.type === 'success'}
                    className={`w-full py-2.5 rounded-xl font-bold text-white shadow-sm transition-all ${
                      bookingLoading || bookingStatus.type === 'success'
                        ? 'bg-indigo-400 cursor-not-allowed' 
                        : 'bg-indigo-600 hover:bg-indigo-700 active:scale-[0.98]'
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
    </div>
  );
};

export default Rooms;
