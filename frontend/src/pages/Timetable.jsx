import React, { useState, useEffect } from 'react';
import { fetchTimetable, fetchBatchElectives, normalizeBatchId } from '../api';

const Timetable = () => {
  const [batchInput, setBatchInput] = useState('');
  const [canonicalBatch, setCanonicalBatch] = useState('');
  const [timetable, setTimetable] = useState([]);
  const [electiveBaskets, setElectiveBaskets] = useState([]);
  const [selectedElectives, setSelectedElectives] = useState({}); // { [basketName]: courseId }
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  
  // Modal state for direct slot elective selection
  const [activeModalBasket, setActiveModalBasket] = useState(null); // { basketName, sessionType, options: [] }

  // Load saved electives when canonicalBatch changes
  useEffect(() => {
    if (canonicalBatch) {
      try {
        const saved = localStorage.getItem(`electives_${canonicalBatch}`);
        if (saved) {
          setSelectedElectives(JSON.parse(saved));
        }
      } catch (e) {
        console.error(e);
      }
    }
  }, [canonicalBatch]);

  // Save electives to localStorage whenever changed
  useEffect(() => {
    if (canonicalBatch && Object.keys(selectedElectives).length > 0) {
      localStorage.setItem(`electives_${canonicalBatch}`, JSON.stringify(selectedElectives));
    }
  }, [selectedElectives, canonicalBatch]);

  const handleFetch = async () => {
    if (!batchInput.trim()) return;
    setLoading(true);
    setError('');
    
    // Normalize batch input (e.g., 1A11 -> 1A1A)
    const norm = normalizeBatchId(batchInput);
    setCanonicalBatch(norm);

    try {
      // 1. Fetch elective baskets for this batch
      let baskets = [];
      try {
        const bInfo = await fetchBatchElectives(norm);
        baskets = bInfo.baskets || [];
        setElectiveBaskets(baskets);
      } catch (err) {
        console.log("No specific baskets found or error:", err);
        setElectiveBaskets([]);
      }

      // 2. Fetch timetable with currently selected electives
      const chosenList = Object.values(selectedElectives).filter(Boolean);
      const data = await fetchTimetable(norm, chosenList);
      setTimetable(data);
    } catch (err) {
      setError(err.message || 'Failed to fetch timetable');
      setTimetable([]);
    } finally {
      setLoading(false);
    }
  };

  // When selectedElectives change, re-fetch or re-evaluate timetable
  const handleElectiveChange = async (basketName, courseId) => {
    const updated = { ...selectedElectives };
    if (!courseId) {
      delete updated[basketName];
    } else {
      updated[basketName] = courseId;
    }
    setSelectedElectives(updated);

    if (canonicalBatch) {
      const chosenList = Object.values(updated).filter(Boolean);
      try {
        const data = await fetchTimetable(canonicalBatch, chosenList);
        setTimetable(data);
      } catch (err) {
        console.error(err);
      }
    }
    setActiveModalBasket(null);
  };

  const getSessionColor = (type, isElective, isChosen) => {
    if (isElective) {
      if (isChosen) {
        return 'bg-purple-50 border-purple-300 text-purple-900 shadow-purple-100/50';
      }
      return 'bg-indigo-50/70 border-indigo-200 text-indigo-900 hover:border-indigo-300';
    }
    switch (type) {
      case 'L': return 'bg-blue-50 border-blue-200 text-blue-800';
      case 'T': return 'bg-yellow-50 border-yellow-200 text-yellow-800';
      case 'P': return 'bg-emerald-50 border-emerald-200 text-emerald-800';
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
                      return null; // Skip spanned cell
                    }

                    const cell = getCellData(day, slot.no);
                    if (cell) {
                      const isTwoSlot = cell.session_type === 'P' || cell.session_type === 'T';
                      if (isTwoSlot) {
                        spannedCells.add(`${day}-${slot.no + 1}`);
                      }

                      const isElec = Boolean(cell.is_elective);
                      const basket = cell.basket_name;
                      const chosenId = basket ? selectedElectives[basket] : null;
                      const hasChosen = Boolean(chosenId);

                      // Title & Subtitle for cell
                      let displayTitle = cell.course_name || cell.course_id;
                      let displayBadge = cell.session_type;
                      let isDefaultElective = false;

                      if (isElec) {
                        if (hasChosen) {
                          // Find course name for chosen
                          const opt = cell.elective_options?.find(o => o.course_id === chosenId);
                          displayTitle = opt ? `${opt.course_name} (${chosenId})` : chosenId;
                          displayBadge = `Elective • ${cell.session_type}`;
                        } else {
                          isDefaultElective = true;
                          displayTitle = cell.session_type === 'P' ? 'Elective Lab' : (cell.session_type === 'T' ? 'Elective Tutorial' : 'Elective Lecture');
                          displayBadge = basket || 'ELECTIVE';
                        }
                      }

                      return (
                        <td key={cellKey} rowSpan={isTwoSlot ? 2 : 1} className="p-2 border-r border-gray-100 min-w-[170px] text-center align-top relative group" style={{ height: '1px' }}>
                          <div 
                            onClick={() => {
                              if (isElec && basket) {
                                setActiveModalBasket({
                                  basketName: basket,
                                  sessionType: cell.session_type,
                                  options: cell.elective_options || [],
                                  currentChosen: chosenId
                                });
                              }
                            }}
                            className={`h-full w-full min-h-[85px] p-3 rounded-xl border flex flex-col justify-between gap-1.5 ${getSessionColor(cell.session_type, isElec, hasChosen)} shadow-sm transition-all duration-300 hover:shadow-md hover:-translate-y-0.5 ${isElec ? 'cursor-pointer ring-offset-1 hover:ring-2 hover:ring-purple-400' : 'cursor-default'}`}
                          >
                            <div>
                              <div className="flex items-center justify-between mb-1">
                                <span className={`text-[10px] font-bold px-1.5 py-0.5 rounded uppercase tracking-wider ${isElec ? 'bg-purple-200/70 text-purple-800' : 'bg-white/60'}`}>
                                  {displayBadge}
                                </span>
                                {isElec && (
                                  <span className="text-[10px] text-purple-600 font-semibold flex items-center gap-0.5">
                                    {hasChosen ? '✓ Selected' : '⚙ Choose'}
                                  </span>
                                )}
                              </div>
                              <span className="font-bold text-xs line-clamp-2 leading-tight">
                                {displayTitle}
                              </span>
                            </div>

                            <div className="mt-auto">
                              {!isDefaultElective && (
                                <div className="flex items-center justify-between opacity-80 text-[11px] font-medium my-0.5">
                                  <span>{cell.faculty_name || cell.faculty_code}</span>
                                </div>
                              )}
                              {isDefaultElective && (
                                <span className="text-[10px] text-purple-700/80 italic block">
                                  Click slot to choose course
                                </span>
                              )}
                              <span className="text-xs font-semibold px-2 py-0.5 rounded-md bg-white/80 w-fit shadow-sm border border-black/5 mx-auto block mt-1">
                                Room {cell.classroom_id}
                              </span>
                            </div>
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
      {/* Batch Input Section */}
      <div className="bg-white p-6 rounded-2xl shadow-sm border border-gray-100">
        <div className="flex items-center justify-between mb-4">
          <div>
            <h2 className="text-2xl font-bold text-gray-900">View Timetable</h2>
            <p className="text-xs text-gray-500 mt-0.5">
              Enter your batch code. Numeric sub-sections like <span className="font-semibold text-blue-600">1A11</span> are automatically mapped to <span className="font-semibold text-blue-600">1A1A</span> (1=A, 2=B, 3=C).
            </p>
          </div>
        </div>

        <div className="flex flex-wrap gap-4 items-end">
          <div className="w-full sm:w-72">
            <label className="block text-sm font-medium text-gray-700 mb-1">Batch Code</label>
            <div className="relative">
              <input 
                type="text" 
                value={batchInput}
                onChange={(e) => setBatchInput(e.target.value)}
                onKeyDown={(e) => e.key === 'Enter' && handleFetch()}
                placeholder="e.g. 1A11, 3C11, 3X11"
                className="w-full px-4 py-2 border border-gray-200 rounded-xl focus:ring-2 focus:ring-blue-500 focus:border-blue-500 outline-none uppercase font-semibold transition-all"
              />
              {batchInput && normalizeBatchId(batchInput) !== batchInput.toUpperCase() && (
                <span className="absolute right-3 top-2.5 text-xs font-bold text-emerald-600 bg-emerald-50 px-2 py-0.5 rounded-md border border-emerald-200">
                  → {normalizeBatchId(batchInput)}
                </span>
              )}
            </div>
          </div>

          <button 
            onClick={handleFetch}
            className="px-6 py-2 bg-blue-600 text-white font-medium rounded-xl hover:bg-blue-700 active:scale-95 transition-all shadow-sm hover:shadow-md"
          >
            Load Timetable
          </button>
        </div>

        {error && (
          <div className="mt-4 p-3 bg-red-50 text-red-600 text-sm rounded-lg border border-red-100 flex items-center gap-2">
            <span>⚠️</span> {error}
          </div>
        )}

        {canonicalBatch && !error && (
          <div className="mt-3 flex items-center gap-2 text-xs text-gray-600">
            <span className="inline-block w-2 h-2 rounded-full bg-emerald-500"></span>
            <span>Displaying timetable for Batch: <strong>{canonicalBatch}</strong></span>
          </div>
        )}
      </div>

      {/* Elective Selection Panel (Method A: Add elective while entering batch) */}
      {electiveBaskets.length > 0 && (
        <div className="bg-gradient-to-r from-purple-50/60 to-indigo-50/60 border border-purple-200/80 rounded-2xl p-5 shadow-sm">
          <div className="flex flex-wrap items-center justify-between gap-2 mb-3">
            <div>
              <h3 className="text-sm font-bold text-purple-950 flex items-center gap-2">
                <span>🎯</span> Choose Your Elective Courses
              </h3>
              <p className="text-xs text-purple-800/80">
                Slots default to generic "Elective Lecture / Lab". Select your elective course below or click directly on any elective slot in the grid.
              </p>
            </div>
            {Object.keys(selectedElectives).length > 0 && (
              <button 
                onClick={() => setSelectedElectives({})}
                className="text-xs text-purple-700 font-semibold hover:underline"
              >
                Reset All Electives
              </button>
            )}
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
            {electiveBaskets.map(basket => {
              const currentVal = selectedElectives[basket.basket_name] || '';
              return (
                <div key={basket.basket_name} className="bg-white/90 border border-purple-200/70 p-3 rounded-xl shadow-xs">
                  <label className="block text-xs font-bold text-purple-900 mb-1">
                    {basket.basket_name}
                  </label>
                  <select
                    value={currentVal}
                    onChange={(e) => handleElectiveChange(basket.basket_name, e.target.value)}
                    className="w-full text-xs py-1.5 px-2 bg-gray-50 border border-purple-200 rounded-lg outline-none focus:ring-1 focus:ring-purple-500 font-medium text-gray-800"
                  >
                    <option value="">(Default: Elective Lecture / Lab)</option>
                    {basket.courses.map(course => (
                      <option key={course.course_id} value={course.course_id}>
                        {course.course_id} - {course.course_name}
                      </option>
                    ))}
                  </select>
                </div>
              );
            })}
          </div>
        </div>
      )}

      {loading && (
        <div className="flex justify-center py-20">
          <div className="w-8 h-8 border-4 border-blue-200 border-t-blue-600 rounded-full animate-spin"></div>
        </div>
      )}

      {!loading && timetable.length > 0 && renderTable()}

      {/* Modal for Selecting Elective Directly from Slot (Method B) */}
      {activeModalBasket && (
        <div className="fixed inset-0 z-50 bg-black/40 backdrop-blur-xs flex items-center justify-center p-4 animate-in fade-in duration-200">
          <div className="bg-white rounded-2xl max-w-lg w-full p-6 shadow-2xl border border-gray-100 space-y-4">
            <div className="flex items-start justify-between">
              <div>
                <span className="text-[10px] font-bold uppercase tracking-wider text-purple-700 bg-purple-100 px-2 py-0.5 rounded-full">
                  Elective Configuration
                </span>
                <h3 className="text-lg font-bold text-gray-900 mt-1">
                  Select Elective for {activeModalBasket.basketName}
                </h3>
                <p className="text-xs text-gray-500">
                  Choose which course you are enrolled in. The slot will automatically show this course.
                </p>
              </div>
              <button 
                onClick={() => setActiveModalBasket(null)}
                className="text-gray-400 hover:text-gray-600 text-lg font-bold p-1 rounded-md"
              >
                ✕
              </button>
            </div>

            <div className="max-h-72 overflow-y-auto space-y-2 pr-1 divide-y divide-gray-50">
              <button
                onClick={() => handleElectiveChange(activeModalBasket.basketName, '')}
                className={`w-full text-left p-3 rounded-xl border text-xs font-semibold flex items-center justify-between transition-all ${
                  !activeModalBasket.currentChosen 
                    ? 'border-purple-500 bg-purple-50/60 text-purple-900 ring-1 ring-purple-500' 
                    : 'border-gray-200 hover:bg-gray-50 text-gray-700'
                }`}
              >
                <div>
                  <span className="block font-bold">Default Mode</span>
                  <span className="text-[11px] text-gray-500 font-normal">Show generic "Elective Lecture / Lab"</span>
                </div>
                {!activeModalBasket.currentChosen && <span className="text-purple-600 font-bold">✓ Active</span>}
              </button>

              {activeModalBasket.options.map(opt => {
                const isSelected = activeModalBasket.currentChosen === opt.course_id;
                return (
                  <button
                    key={opt.course_id}
                    onClick={() => handleElectiveChange(activeModalBasket.basketName, opt.course_id)}
                    className={`w-full text-left p-3 rounded-xl border text-xs flex items-center justify-between transition-all ${
                      isSelected 
                        ? 'border-purple-600 bg-purple-50 text-purple-950 ring-1 ring-purple-600 font-bold' 
                        : 'border-gray-200 hover:border-purple-300 hover:bg-purple-50/30 text-gray-800'
                    }`}
                  >
                    <div>
                      <div className="flex items-center gap-2">
                        <span className="font-mono font-bold text-purple-800 bg-purple-100/60 px-1.5 py-0.5 rounded text-[10px]">
                          {opt.course_id}
                        </span>
                        <span className="font-semibold text-gray-900">{opt.course_name}</span>
                      </div>
                      {opt.focus_area && (
                        <span className="text-[10px] text-gray-500 block mt-0.5 italic">
                          Specialization: {opt.focus_area}
                        </span>
                      )}
                    </div>
                    {isSelected && <span className="text-purple-600 font-bold">✓ Selected</span>}
                  </button>
                );
              })}
            </div>

            <div className="flex justify-end pt-2 border-t border-gray-100">
              <button
                onClick={() => setActiveModalBasket(null)}
                className="px-4 py-2 bg-gray-100 hover:bg-gray-200 text-gray-700 text-xs font-semibold rounded-xl transition-all"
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

export default Timetable;
