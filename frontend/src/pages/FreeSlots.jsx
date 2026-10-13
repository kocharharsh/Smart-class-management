import React, { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { fetchFreeSlots } from '../api';
import { Clock } from 'lucide-react';

const FreeSlots = () => {
  const [batchInput, setBatchInput] = useState('');
  const navigate = useNavigate();
  const [freeSlots, setFreeSlots] = useState([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');

  const handleFetch = async () => {
    if (!batchInput.trim()) return;
    const batchIds = batchInput.split(',').map(s => s.trim()).filter(s => s);
    if (batchIds.length === 0) return;
    
    setLoading(true);
    setError('');
    try {
      const data = await fetchFreeSlots(batchIds);
      // Group by day
      const grouped = data.reduce((acc, slot) => {
        if (!acc[slot.day_of_week]) acc[slot.day_of_week] = [];
        acc[slot.day_of_week].push(slot);
        return acc;
      }, {});
      setFreeSlots(grouped);
    } catch (err) {
      setError(err.message || 'Failed to fetch free slots');
      setFreeSlots([]);
    } finally {
      setLoading(false);
    }
  };

  const formatTime = (timeStr) => {
    return timeStr.slice(0, 5); // Assuming HH:MM:SS, format to HH:MM
  };

  const daysOrder = ['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY'];
  const availableDays = Object.keys(freeSlots).sort((a, b) => daysOrder.indexOf(a) - daysOrder.indexOf(b));

  return (
    <div className="space-y-6 animate-in fade-in duration-500 max-w-4xl mx-auto">
      <div className="bg-white p-6 rounded-2xl shadow-sm border border-gray-100">
        <h2 className="text-2xl font-bold text-gray-900 mb-4 flex items-center">
          <Clock className="w-6 h-6 mr-2 text-blue-600" />
          Find Free Slots
        </h2>
        <div className="flex gap-4 items-end">
          <div className="flex-1">
            <label className="block text-sm font-medium text-gray-700 mb-1">Batches</label>
            <input 
              type="text" 
              value={batchInput}
              onChange={(e) => setBatchInput(e.target.value)}
              placeholder="e.g. 1A11, 1A12"
              className="w-full px-4 py-2 border border-gray-200 rounded-xl focus:ring-2 focus:ring-blue-500 focus:border-blue-500 outline-none transition-all"
            />
          </div>
          <button 
            onClick={handleFetch}
            className="px-6 py-2 bg-blue-600 text-white font-medium rounded-xl hover:bg-blue-700 active:scale-95 transition-all shadow-sm hover:shadow-md"
          >
            Search
          </button>
        </div>
        {error && <div className="mt-4 p-3 bg-red-50 text-red-600 text-sm rounded-lg border border-red-100">{error}</div>}
      </div>

      {loading && (
        <div className="flex justify-center py-20">
          <div className="w-8 h-8 border-4 border-blue-200 border-t-blue-600 rounded-full animate-spin"></div>
        </div>
      )}

      {!loading && availableDays.length > 0 && (
        <div className="grid gap-6 md:grid-cols-2">
          {availableDays.map(day => (
            <div key={day} className="bg-white rounded-2xl shadow-sm border border-gray-100 overflow-hidden">
              <div className="bg-gray-50 px-5 py-3 border-b border-gray-100">
                <h3 className="font-semibold text-gray-800 tracking-wide">{day}</h3>
              </div>
              <ul className="divide-y divide-gray-50">
                {freeSlots[day].sort((a, b) => a.slot_no - b.slot_no).map((slot, idx) => (
                  <li key={idx} className="border-b border-gray-50 last:border-0">
                    <button 
                      onClick={() => navigate('/rooms', { state: { targetDay: day, targetSlot: slot.slot_no } })}
                      className="w-full px-5 py-4 flex items-center justify-between hover:bg-gray-50/80 transition-colors text-left group"
                    >
                      <div className="flex items-center">
                        <div className="w-10 h-10 rounded-full bg-blue-50 flex items-center justify-center text-blue-600 font-bold mr-4 group-hover:bg-blue-100 transition-colors">
                          {slot.slot_no}
                        </div>
                        <div>
                          <p className="text-sm font-medium text-gray-900 group-hover:text-blue-700 transition-colors">Slot {slot.slot_no}</p>
                          <p className="text-xs text-gray-500">{formatTime(slot.start_time)} - {formatTime(slot.end_time)}</p>
                        </div>
                      </div>
                      <span className="text-xs font-medium px-3 py-1.5 bg-green-50 text-green-700 rounded-full border border-green-200 group-hover:bg-green-100 transition-colors shadow-sm">
                        Book Room
                      </span>
                    </button>
                  </li>
                ))}
              </ul>
            </div>
          ))}
        </div>
      )}
      
      {!loading && availableDays.length === 0 && freeSlots && Object.keys(freeSlots).length === 0 && batchInput && !error && (
        <div className="bg-white p-10 rounded-2xl shadow-sm border border-gray-100 text-center">
          <p className="text-gray-500">No free slots found for the selected batches.</p>
        </div>
      )}
    </div>
  );
};

export default FreeSlots;
