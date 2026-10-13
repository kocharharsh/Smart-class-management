import React, { useState } from 'react';
import { fetchTimetable } from '../api';

const Timetable = () => {
  const [batchId, setBatchId] = useState('');
  const [timetable, setTimetable] = useState([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');

  const handleFetch = async () => {
    if (!batchId) return;
    setLoading(true);
    setError('');
    try {
      const data = await fetchTimetable(batchId);
      setTimetable(data);
    } catch (err) {
      setError(err.message || 'Failed to fetch timetable');
      setTimetable([]);
    } finally {
      setLoading(false);
    }
  };

  const getSessionColor = (type) => {
    switch (type) {
      case 'L': return 'bg-blue-50 border-blue-200 text-blue-800';
      case 'T': return 'bg-yellow-50 border-yellow-200 text-yellow-800';
      case 'P': return 'bg-green-50 border-green-200 text-green-800';
      default: return 'bg-gray-50 border-gray-200 text-gray-800';
    }
  };

  const days = ['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY'];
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

  const getCellData = (day, slotNo) => {
    return timetable.find(entry => entry.day_of_week === day && entry.slot_no === slotNo);
  };

  const renderTable = () => {
    const spannedCells = new Set();

    return (
      <div className="bg-white rounded-2xl shadow-sm border border-gray-100 overflow-hidden">
        <div className="overflow-x-auto">
          <table className="w-full text-sm text-left">
            <thead className="bg-gray-50 border-b border-gray-100">
              <tr>
                <th className="px-4 py-4 font-semibold text-gray-700 uppercase tracking-wider text-xs text-center border-r border-gray-100">Time \ Day</th>
                {days.map(day => (
                  <th key={day} className="px-6 py-4 font-semibold text-gray-700 uppercase tracking-wider text-xs text-center border-r border-gray-100">
                    {day}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody className="divide-y divide-gray-100">
              {slots.map(slot => (
                <tr key={slot.no} className="hover:bg-gray-50/50 transition-colors">
                  <td className="px-3 py-4 font-medium text-gray-600 border-r border-gray-100 bg-gray-50/50 text-center whitespace-nowrap">
                    {slot.time}
                  </td>
                  {days.map(day => {
                    const cellKey = `${day}-${slot.no}`;
                    if (spannedCells.has(cellKey)) {
                      return null; // Skip this cell as it's spanned by the previous row
                    }

                    const cell = getCellData(day, slot.no);
                    if (cell) {
                      const isTwoSlot = cell.session_type === 'P' || cell.session_type === 'T';
                      if (isTwoSlot) {
                        spannedCells.add(`${day}-${slot.no + 1}`);
                      }
                      
                      return (
                        <td key={cellKey} rowSpan={isTwoSlot ? 2 : 1} className="p-2 border-r border-gray-100 min-w-[160px] text-center align-top relative group" style={{ height: '1px' }}>
                          <div className={`h-full w-full min-h-[80px] p-3 rounded-xl border flex flex-col justify-center gap-1.5 ${getSessionColor(cell.session_type)} shadow-sm transition-all duration-300 hover:shadow-md hover:-translate-y-0.5 cursor-default`}>
                            <span className="font-bold text-sm line-clamp-2">{cell.course_name || cell.course_id}</span>
                            <div className="flex items-center justify-between mt-1 opacity-90">
                              <span className="text-xs font-medium">{cell.faculty_name || cell.faculty_code}</span>
                              <span className="text-[10px] font-bold px-1.5 py-0.5 rounded bg-white/60 uppercase">{cell.session_type}</span>
                            </div>
                            <span className="text-xs font-medium px-2 py-1 rounded-lg bg-white/80 w-fit mt-1 shadow-sm border border-black/5 mx-auto">Room {cell.classroom_id}</span>
                          </div>
                        </td>
                      );
                    } else {
                      return (
                        <td key={cellKey} className="p-2 border-r border-gray-100 min-w-[160px] text-center align-top relative group">
                          <div className="absolute inset-0 flex items-center justify-center opacity-0 group-hover:opacity-100 transition-opacity">
                            <span className="text-xs font-medium text-gray-400 bg-gray-100 px-2 py-1 rounded-md">Free</span>
                          </div>
                        </td>
                      );
                    }
                  })}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    );
  };

  return (
    <div className="space-y-6 animate-in fade-in duration-500">
      <div className="bg-white p-6 rounded-2xl shadow-sm border border-gray-100">
        <h2 className="text-2xl font-bold text-gray-900 mb-4">View Timetable</h2>
        <div className="flex gap-4 items-end">
          <div className="flex-1 max-w-xs">
            <label className="block text-sm font-medium text-gray-700 mb-1">Batch ID</label>
            <input 
              type="text" 
              value={batchId}
              onChange={(e) => setBatchId(e.target.value)}
              placeholder="e.g. 1A11"
              className="w-full px-4 py-2 border border-gray-200 rounded-xl focus:ring-2 focus:ring-blue-500 focus:border-blue-500 outline-none transition-all"
            />
          </div>
          <button 
            onClick={handleFetch}
            className="px-6 py-2 bg-blue-600 text-white font-medium rounded-xl hover:bg-blue-700 active:scale-95 transition-all shadow-sm hover:shadow-md"
          >
            Load Timetable
          </button>
        </div>
        {error && <div className="mt-4 p-3 bg-red-50 text-red-600 text-sm rounded-lg border border-red-100">{error}</div>}
      </div>

      {loading && (
        <div className="flex justify-center py-20">
          <div className="w-8 h-8 border-4 border-blue-200 border-t-blue-600 rounded-full animate-spin"></div>
        </div>
      )}

      {!loading && timetable.length > 0 && renderTable()}
    </div>
  );
};

export default Timetable;
