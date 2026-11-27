import React, { useState, useMemo, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import { fetchFreeSlots, fetchFacultyList, normalizeBatchId } from '../api';
import { 
  YEAR_OPTIONS, 
  getDepartmentsForYear, 
  getOnlyBatchesForDepartment, 
  getGroupsForDepartment,
  parseBatchCode 
} from '../batchData';
import SearchableDropdown from '../components/SearchableDropdown';
import GooeyInput from '../components/GooeyInput';
import { 
  Clock, 
  Plus, 
  X, 
  ChevronRight, 
  ChevronLeft, 
  RotateCcw, 
  AlertCircle, 
  Users, 
  Layers,
  GraduationCap,
  CalendarCheck
} from 'lucide-react';

const FreeSlots = () => {
  const navigate = useNavigate();

  // Mode: 'batch' (specific practical sub-batch) | 'group' (lecture group) | 'faculty'
  const [entryType, setEntryType] = useState('batch');

  // Input states
  const [selectedYear, setSelectedYear] = useState('');
  const [selectedDept, setSelectedDept] = useState('');
  const [selectedBatch, setSelectedBatch] = useState('');
  const [codeInput, setCodeInput] = useState('');

  const [yearInputText, setYearInputText] = useState('');
  const [deptInputText, setDeptInputText] = useState('');
  const [batchInputText, setBatchInputText] = useState('');

  // Faculty selection states
  const [facultyList, setFacultyList] = useState([]);
  const [selectedFaculty, setSelectedFaculty] = useState('');
  const [facultyInputText, setFacultyInputText] = useState('');
  const [includeFaculty, setIncludeFaculty] = useState(true);

  // Selected list of items: [{ id: '3C11', type: 'batch' }, { id: 'ABP', type: 'faculty' }]
  const [selectedList, setSelectedList] = useState([]);

  // Results & UI states
  const [freeSlots, setFreeSlots] = useState({});
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [isInputCollapsed, setIsInputCollapsed] = useState(false);

  // Load faculty list for autocomplete
  useEffect(() => {
    let mounted = true;
    fetchFacultyList().then(data => {
      if (mounted && Array.isArray(data)) {
        setFacultyList(data);
      }
    }).catch(() => {});
    return () => { mounted = false; };
  }, []);

  // Department options based on selected Year
  const departmentOptions = useMemo(() => {
    return getDepartmentsForYear(selectedYear);
  }, [selectedYear]);

  // Batch or Group options based on entryType, selectedYear, and selectedDept
  const batchOrGroupOptions = useMemo(() => {
    if (!selectedYear || !selectedDept) return [];
    if (entryType === 'group') {
      return getGroupsForDepartment(selectedYear, selectedDept);
    }
    return getOnlyBatchesForDepartment(selectedYear, selectedDept);
  }, [entryType, selectedYear, selectedDept]);

  // Faculty options for dropdown
  const facultyOptions = useMemo(() => {
    return facultyList.map(f => ({
      value: f.faculty_code,
      label: `${f.faculty_code} - ${f.full_name || f.faculty_code} (${f.role || 'Faculty'})`
    }));
  }, [facultyList]);

  // Handle Year selection
  const handleYearChange = (text) => {
    setYearInputText(text);
    if (!text) {
      setSelectedYear('');
      setSelectedDept('');
      setSelectedBatch('');
    }
  };

  const handleYearSelect = (option) => {
    const val = option.value;
    setSelectedYear(val);
    setYearInputText(val);
    setSelectedDept('');
    setDeptInputText('');
    setSelectedBatch('');
    setBatchInputText('');
  };

  // Handle Dept selection
  const handleDeptChange = (text) => {
    setDeptInputText(text);
    if (!text) {
      setSelectedDept('');
      setSelectedBatch('');
    }
  };

  const handleDeptSelect = (option) => {
    const val = option.value;
    setSelectedDept(val);
    setDeptInputText(`${option.value} (${option.code})`);
    setSelectedBatch('');
    setBatchInputText('');
  };

  // Handle Batch / Group selection
  const handleBatchChange = (text) => {
    setBatchInputText(text);
    if (!text) setSelectedBatch('');
  };

  const handleBatchSelect = (option) => {
    setSelectedBatch(option.value);
    setBatchInputText(option.label);
    setCodeInput(option.value);
  };

  // Handle Faculty selection
  const handleFacultyChange = (text) => {
    setFacultyInputText(text);
    if (!text) setSelectedFaculty('');
  };

  const handleFacultySelect = (option) => {
    setSelectedFaculty(option.value);
    setFacultyInputText(option.label);
    setCodeInput(option.value);
  };

  // Handle typing in the Whole Code Input (auto-parse if matched)
  const handleCodeInputChange = (e) => {
    const val = e.target.value.toUpperCase();
    setCodeInput(val);

    if (entryType === 'faculty') {
      const match = facultyList.find(f => f.faculty_code.toUpperCase() === val);
      if (match) {
        setSelectedFaculty(match.faculty_code);
        setFacultyInputText(`${match.faculty_code} - ${match.full_name || match.faculty_code}`);
      }
      return;
    }

    const parsed = parseBatchCode(val);
    if (parsed && parsed.year) {
      setSelectedYear(parsed.year);
      setYearInputText(parsed.year);

      if (parsed.branch) {
        setSelectedDept(parsed.branch);
        setDeptInputText(parsed.code ? `${parsed.branch} (${parsed.code})` : parsed.branch);
      }
      if (parsed.batchCode) {
        setSelectedBatch(parsed.batchCode);
        setBatchInputText(parsed.batchNo || parsed.batchCode);
      }
    }
  };

  // Reset current single entry inputs
  const resetEntryInputs = () => {
    setSelectedYear('');
    setSelectedDept('');
    setSelectedBatch('');
    setSelectedFaculty('');
    setCodeInput('');
    setYearInputText('');
    setDeptInputText('');
    setBatchInputText('');
    setFacultyInputText('');
    setError('');
  };

  // Fetch free slots for a list of items
  const fetchSlotsForList = async (list, incFac = includeFaculty) => {
    if (!list || list.length === 0) {
      setFreeSlots({});
      return;
    }
    setLoading(true);
    setError('');
    try {
      const data = await fetchFreeSlots(list, incFac);
      const grouped = data.reduce((acc, slot) => {
        if (!acc[slot.day_of_week]) acc[slot.day_of_week] = [];
        acc[slot.day_of_week].push(slot);
        return acc;
      }, {});
      setFreeSlots(grouped);
      if (list.length > 0) {
        setIsInputCollapsed(true);
      }
    } catch (err) {
      setError(err.message || 'Failed to fetch free slots for the selection.');
      setFreeSlots({});
    } finally {
      setLoading(false);
    }
  };

  // Add current batch, group, or faculty to the list
  const handleAddToList = () => {
    let raw = '';
    if (entryType === 'faculty') {
      raw = (codeInput.trim().toUpperCase() || selectedFaculty).trim().toUpperCase();
      if (!raw) {
        setError('Please select or enter a faculty code (e.g. ABP).');
        return;
      }
    } else {
      raw = codeInput.trim().toUpperCase() || selectedBatch;
      if (!raw) {
        setError('Please select or enter a batch or group code.');
        return;
      }
    }

    const finalId = entryType === 'faculty' ? raw : normalizeBatchId(raw);
    const alreadyExists = selectedList.some(item => item.id.toUpperCase() === finalId.toUpperCase());
    if (alreadyExists) {
      setError(`${finalId} is already in the list.`);
      return;
    }

    const updated = [...selectedList, { id: finalId, type: entryType }];
    setSelectedList(updated);
    resetEntryInputs();
    fetchSlotsForList(updated, includeFaculty);
  };

  // Remove an item from the list
  const handleRemoveItem = (idToRemove) => {
    const updated = selectedList.filter(item => item.id !== idToRemove);
    setSelectedList(updated);
    fetchSlotsForList(updated, includeFaculty);
  };

  // Clear all items
  const handleClearAll = () => {
    setSelectedList([]);
    setFreeSlots({});
    resetEntryInputs();
    setIsInputCollapsed(false);
  };

  const formatTime = (timeStr) => {
    return timeStr ? timeStr.slice(0, 5) : '';
  };

  const daysOrder = ['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY', 'SATURDAY'];
  const availableDays = Object.keys(freeSlots).sort((a, b) => daysOrder.indexOf(a) - daysOrder.indexOf(b));

  return (
    <div className="h-full w-full flex flex-row gap-2 overflow-hidden overflow-x-hidden relative">
      {/* Left Input Tab adjacent to sidebar */}
      {isInputCollapsed && selectedList.length > 0 ? (
        <div 
          onClick={() => setIsInputCollapsed(false)}
          className="w-10 sm:w-11 shrink-0 h-full bg-white dark:bg-[#1E1B18] rounded-2xl border border-[#EAE5DE] dark:border-[#2E2A25] shadow-xs flex flex-col items-center justify-between py-3 cursor-pointer hover:border-[#C2410C]/60 hover:shadow-md transition-all group select-none"
          title="Click to open batch/group selection"
        >
          <div className="p-1.5 rounded-lg bg-[#FAF8F5] dark:bg-[#25221F] text-[#C2410C] group-hover:scale-110 transition-transform">
            <Clock className="w-4 h-4" />
          </div>

          <div className="flex-1 flex items-center justify-center py-2">
            <span className="font-serif font-bold text-xs tracking-wider text-[#1C1917] dark:text-[#F5F5F4] [writing-mode:vertical-rl] rotate-180 uppercase">
              {selectedList.length} Selected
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
              <Clock className="w-4 h-4 text-[#C2410C]" />
              Find Free Slots
            </h2>
            <div className="flex items-center gap-1">
              {selectedList.length > 0 && (
                <button
                  type="button"
                  onClick={() => setIsInputCollapsed(true)}
                  className="p-1 text-[#78716C] dark:text-[#A8A29E] hover:text-[#1C1917] dark:hover:text-[#F5F5F4] rounded-lg hover:bg-[#FAF8F5] dark:hover:bg-[#25221F] transition-colors cursor-pointer"
                  title="Collapse Tab"
                >
                  <ChevronLeft className="w-4 h-4" />
                </button>
              )}
              {selectedList.length > 0 && (
                <button
                  type="button"
                  onClick={handleClearAll}
                  className="p-1 text-[#78716C] dark:text-[#A8A29E] hover:text-[#B91C1C] rounded-lg hover:bg-red-50 dark:hover:bg-red-950/20 transition-colors cursor-pointer"
                  title="Clear all"
                >
                  <RotateCcw className="w-3.5 h-3.5" />
                </button>
              )}
            </div>
          </div>

          <div className="space-y-3 flex-1 overflow-y-auto pr-1">
            {/* Entry Mode Toggle: Batch vs Group vs Faculty */}
            <div>
              <label className="block text-[11px] font-semibold text-[#78716C] dark:text-[#A8A29E] mb-1.5 uppercase tracking-wider font-sans">
                Selection Type
              </label>
              <div className="grid grid-cols-3 gap-1 p-1 bg-[#FAF8F5] dark:bg-[#25221F] rounded-xl border border-[#EAE5DE] dark:border-[#2E2A25]">
                <button
                  type="button"
                  onClick={() => {
                    setEntryType('batch');
                    setSelectedBatch('');
                    setBatchInputText('');
                    setCodeInput('');
                  }}
                  className={`py-1.5 px-1.5 text-xs font-sans rounded-lg font-medium transition-all cursor-pointer text-center ${
                    entryType === 'batch'
                      ? 'bg-white dark:bg-[#1E1B18] text-[#C2410C] font-semibold shadow-xs border border-[#EAE5DE] dark:border-[#2E2A25]'
                      : 'text-[#78716C] dark:text-[#A8A29E] hover:text-[#1C1917] dark:hover:text-[#F5F5F4]'
                  }`}
                >
                  Batch
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setEntryType('group');
                    setSelectedBatch('');
                    setBatchInputText('');
                    setCodeInput('');
                  }}
                  className={`py-1.5 px-1.5 text-xs font-sans rounded-lg font-medium transition-all cursor-pointer text-center ${
                    entryType === 'group'
                      ? 'bg-white dark:bg-[#1E1B18] text-[#C2410C] font-semibold shadow-xs border border-[#EAE5DE] dark:border-[#2E2A25]'
                      : 'text-[#78716C] dark:text-[#A8A29E] hover:text-[#1C1917] dark:hover:text-[#F5F5F4]'
                  }`}
                >
                  Group
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setEntryType('faculty');
                    setSelectedFaculty('');
                    setFacultyInputText('');
                    setCodeInput('');
                  }}
                  className={`py-1.5 px-1.5 text-xs font-sans rounded-lg font-medium transition-all cursor-pointer text-center ${
                    entryType === 'faculty'
                      ? 'bg-white dark:bg-[#1E1B18] text-[#C2410C] font-semibold shadow-xs border border-[#EAE5DE] dark:border-[#2E2A25]'
                      : 'text-[#78716C] dark:text-[#A8A29E] hover:text-[#1C1917] dark:hover:text-[#F5F5F4]'
                  }`}
                >
                  Faculty
                </button>
              </div>
            </div>

            {/* Inputs based on selection type */}
            {entryType === 'faculty' ? (
              <div className="space-y-2.5">
                <SearchableDropdown
                  id="faculty-select"
                  label="Select Faculty"
                  placeholder="Search by code or name..."
                  value={selectedFaculty}
                  displayValue={facultyInputText}
                  options={facultyOptions}
                  onChange={handleFacultyChange}
                  onSelect={handleFacultySelect}
                />

                <div>
                  <label className="block text-xs font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1 font-sans">
                    Or Enter Faculty Code
                  </label>
                  <GooeyInput 
                    id="faculty-code-input"
                    type="text" 
                    value={codeInput}
                    onChange={handleCodeInputChange}
                    onKeyDown={(e) => e.key === 'Enter' && handleAddToList()}
                    placeholder="e.g. ABP, AMR, HS, PK"
                    inputClassName="font-bold tracking-wide uppercase text-xs py-2"
                  />
                </div>
              </div>
            ) : (
              <>
                {/* Cascading Dropdowns: Same as Timetable Page */}
                <SearchableDropdown
                  id="year-select"
                  label="1. Year (1, 2, 3, 4)"
                  placeholder="Select Year..."
                  value={selectedYear}
                  displayValue={yearInputText}
                  options={YEAR_OPTIONS}
                  onChange={handleYearChange}
                  onSelect={handleYearSelect}
                />

                {selectedYear && (
                  <SearchableDropdown
                    id="dept-select"
                    label="2. Department or Code"
                    placeholder="e.g. COE, AIML..."
                    value={selectedDept}
                    displayValue={deptInputText}
                    options={departmentOptions}
                    onChange={handleDeptChange}
                    onSelect={handleDeptSelect}
                  />
                )}

                {selectedYear && selectedDept && (
                  <SearchableDropdown
                    id="batch-group-select"
                    label={entryType === 'batch' ? '3. Batch No' : '3. Lecture Group'}
                    placeholder={entryType === 'batch' ? 'Select Batch...' : 'Select Group...'}
                    value={selectedBatch}
                    displayValue={batchInputText}
                    options={batchOrGroupOptions}
                    onChange={handleBatchChange}
                    onSelect={handleBatchSelect}
                  />
                )}

                {/* Whole Code with Gooey Input */}
                <div>
                  <label className="block text-xs font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1 font-sans">
                    {entryType === 'batch' ? 'Batch Code' : 'Group Code'}
                  </label>
                  <GooeyInput 
                    id="batch-group-code-input"
                    type="text" 
                    value={codeInput}
                    onChange={handleCodeInputChange}
                    onKeyDown={(e) => e.key === 'Enter' && handleAddToList()}
                    placeholder={entryType === 'batch' ? 'e.g. 1A11, 3C11, 3Q1B' : 'e.g. 1A1, 2C1, 3C1, 3Q1'}
                    inputClassName="font-bold tracking-wide uppercase text-xs py-2"
                    suffix={
                      codeInput && normalizeBatchId(codeInput) !== codeInput.toUpperCase() ? (
                        <span className="text-[10px] font-bold text-[#C2410C] bg-[#C2410C]/10 px-1.5 py-0.5 rounded-md border border-[#C2410C]/20 pointer-events-none">
                          → {normalizeBatchId(codeInput)}
                        </span>
                      ) : null
                    }
                  />
                </div>
              </>
            )}

            {/* Add Button */}
            <button 
              type="button"
              onClick={handleAddToList}
              disabled={entryType === 'faculty' ? (!codeInput.trim() && !selectedFaculty) : (!codeInput.trim() && !selectedBatch)}
              className="w-full py-2 bg-[#C2410C] hover:bg-[#9A3412] active:scale-[0.98] disabled:opacity-50 disabled:cursor-not-allowed text-white font-medium text-xs rounded-lg transition-all shadow-[0_2px_8px_rgba(194,65,12,0.2)] flex items-center justify-center gap-1.5 cursor-pointer font-sans selection:bg-white selection:text-[#C2410C]"
            >
              <Plus className="w-3.5 h-3.5" />
              <span>
                {entryType === 'faculty' 
                  ? 'Add Faculty to List' 
                  : entryType === 'batch' 
                    ? 'Add Batch to List' 
                    : 'Add Group to List'}
              </span>
            </button>

            {error && (
              <div className="p-2.5 bg-red-50 dark:bg-red-950/40 text-[#B91C1C] dark:text-red-400 text-xs rounded-xl border border-red-200/60 dark:border-red-900/50 flex items-center gap-2 font-sans">
                <AlertCircle className="w-3.5 h-3.5 shrink-0" />
                <span>{error}</span>
              </div>
            )}

            {/* Faculty Schedule Consideration Toggle */}
            <label className="flex items-start gap-2 p-2 rounded-xl bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE] dark:border-[#2E2A25] cursor-pointer hover:border-[#C2410C]/40 transition-colors select-none">
              <input
                type="checkbox"
                checked={includeFaculty}
                onChange={(e) => {
                  const val = e.target.checked;
                  setIncludeFaculty(val);
                  if (selectedList.length > 0) {
                    fetchSlotsForList(selectedList, val);
                  }
                }}
                className="mt-0.5 w-3.5 h-3.5 rounded accent-[#C2410C] text-[#C2410C] focus:ring-[#C2410C]"
              />
              <div className="flex-1 min-w-0">
                <span className="text-[11px] font-semibold text-[#1C1917] dark:text-[#F5F5F4] block truncate">
                  Consider Faculty Timetables
                </span>
                <span className="text-[10px] text-[#78716C] dark:text-[#A8A29E] block leading-tight">
                  Exclude slots when teaching faculty are busy or added classes
                </span>
              </div>
            </label>

            {/* List of Added Items */}
            <div className="pt-2 border-t border-[#EAE5DE] dark:border-[#2E2A25] space-y-2">
              <div className="flex items-center justify-between text-xs font-sans">
                <span className="font-serif font-semibold text-[#1C1917] dark:text-[#F5F5F4] flex items-center gap-1.5">
                  <Users className="w-3.5 h-3.5 text-[#C2410C]" />
                  Selected ({selectedList.length})
                </span>
                {selectedList.length > 0 && (
                  <button
                    type="button"
                    onClick={handleClearAll}
                    className="text-[10px] text-[#78716C] dark:text-[#A8A29E] hover:text-[#B91C1C] transition-colors"
                  >
                    Clear All
                  </button>
                )}
              </div>

              {selectedList.length === 0 ? (
                <div className="p-3 rounded-xl bg-[#FAF8F5]/60 dark:bg-[#25221F]/60 border border-dashed border-[#EAE5DE] dark:border-[#2E2A25] text-center">
                  <p className="text-[11px] font-sans text-[#78716C] dark:text-[#A8A29E]">
                    No batches, groups, or faculty added yet.
                  </p>
                </div>
              ) : (
                <div className="flex flex-wrap gap-1.5 max-h-40 overflow-y-auto pr-1">
                  {selectedList.map((item) => (
                    <div 
                      key={item.id}
                      className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE] dark:border-[#2E2A25] text-xs font-sans text-[#1C1917] dark:text-[#F5F5F4] shadow-2xs"
                    >
                      <span className="font-mono font-bold text-[11px]">{item.id}</span>
                      <span className={`text-[9px] px-1 py-0.2 rounded font-sans uppercase font-medium ${
                        item.type === 'faculty'
                          ? 'bg-amber-100 dark:bg-amber-950/60 text-amber-800 dark:text-amber-300 border border-amber-300/60 dark:border-amber-800/60'
                          : item.type === 'group' 
                            ? 'bg-[#C2410C]/10 text-[#C2410C]' 
                            : 'bg-stone-200/60 dark:bg-stone-700/60 text-[#78716C] dark:text-[#A8A29E]'
                      }`}>
                        {item.type}
                      </span>
                      <button
                        type="button"
                        onClick={() => handleRemoveItem(item.id)}
                        className="text-[#78716C] hover:text-[#B91C1C] p-0.5 rounded transition-colors"
                        title="Remove"
                      >
                        <X className="w-3 h-3" />
                      </button>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </div>
        </div>
      )}

      {/* Right Side Results Display */}
      <div className="flex-1 min-w-0 h-full flex flex-col bg-white dark:bg-[#1E1B18] rounded-2xl border border-[#EAE5DE] dark:border-[#2E2A25] shadow-xs overflow-hidden">
        {loading ? (
          <div className="flex-1 flex items-center justify-center">
            <div className="w-8 h-8 border-3 border-[#C2410C]/20 border-t-[#C2410C] rounded-full animate-spin" />
          </div>
        ) : selectedList.length > 0 && availableDays.length > 0 ? (
          <div className="flex-1 min-h-0 flex flex-col overflow-hidden">
            {/* Header Toolbar */}
            <div className="h-9 px-3 border-b border-[#EAE5DE] dark:border-[#2E2A25] flex items-center justify-between shrink-0 bg-[#FAF8F5]/60 dark:bg-[#25221F]/60 text-xs">
              <div className="flex items-center gap-2">
                <span className="font-serif font-semibold text-xs text-[#1C1917] dark:text-[#F5F5F4]">
                  Common Free Slots
                </span>
                <span className="text-[11px] text-[#78716C] dark:text-[#A8A29E]">
                  ({selectedList.map(s => s.id).join(', ')})
                </span>
              </div>
              <span className="text-[10px] text-[#78716C] dark:text-[#A8A29E]">
                Across all selected batches, groups & faculty schedules
              </span>
            </div>

            {/* Days Grid */}
            <div className="flex-1 min-h-0 overflow-y-auto p-3">
              <div className="grid gap-3 grid-cols-1 md:grid-cols-2 lg:grid-cols-3 xl:grid-cols-5">
                {availableDays.map(day => (
                  <div key={day} className="bg-[#FAF8F5]/60 dark:bg-[#25221F]/60 rounded-xl border border-[#EAE5DE] dark:border-[#2E2A25] overflow-hidden flex flex-col">
                    <div className="px-3 py-2 border-b border-[#EAE5DE] dark:border-[#2E2A25] bg-[#FAF8F5] dark:bg-[#25221F] flex items-center justify-between">
                      <h3 className="font-serif text-xs font-semibold text-[#1C1917] dark:text-[#F5F5F4] tracking-tight">{day}</h3>
                      <span className="text-[10px] font-mono text-[#78716C] dark:text-[#A8A29E]">
                        {freeSlots[day].length} free
                      </span>
                    </div>
                    <ul className="divide-y divide-[#EAE5DE]/60 dark:divide-[#2E2A25] overflow-y-auto max-h-[calc(100vh-160px)]">
                      {freeSlots[day].sort((a, b) => a.slot_no - b.slot_no).map((slot, idx) => (
                        <li key={idx}>
                          <button 
                            onClick={() => navigate('/rooms', { state: { targetDay: day, targetSlot: slot.slot_no } })}
                            className="w-full px-2.5 py-2 flex items-center justify-between hover:bg-white dark:hover:bg-[#1E1B18] transition-colors text-left group cursor-pointer"
                          >
                            <div className="flex items-center gap-2">
                              <span className="w-6 h-6 rounded-md bg-[#C2410C]/10 text-[#C2410C] flex items-center justify-center font-mono font-bold text-[10px] group-hover:bg-[#C2410C] group-hover:text-white transition-colors">
                                P{slot.slot_no}
                              </span>
                              <div>
                                <p className="font-mono text-[10px] text-[#78716C] dark:text-[#A8A29E]">
                                  {formatTime(slot.start_time)} - {formatTime(slot.end_time)}
                                </p>
                              </div>
                            </div>
                            <span className="text-[10px] font-sans font-medium px-2 py-0.5 bg-white dark:bg-[#1E1B18] text-[#1C1917] dark:text-[#F5F5F4] rounded-md border border-[#EAE5DE] dark:border-[#2E2A25] group-hover:bg-[#C2410C] group-hover:text-white group-hover:border-[#C2410C] transition-colors">
                              Book
                            </span>
                          </button>
                        </li>
                      ))}
                    </ul>
                  </div>
                ))}
              </div>
            </div>
          </div>
        ) : selectedList.length > 0 && availableDays.length === 0 ? (
          <div className="flex-1 flex flex-col items-center justify-center p-8 text-center select-none">
            <div className="w-12 h-12 rounded-2xl bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE] dark:border-[#2E2A25] flex items-center justify-center text-[#78716C] mb-3 shadow-xs">
              <Clock className="w-6 h-6" />
            </div>
            <h3 className="font-serif text-base font-medium text-[#1C1917] dark:text-[#F5F5F4]">
              No Mutual Free Slots Found
            </h3>
            <p className="font-sans text-xs text-[#78716C] dark:text-[#A8A29E] max-w-sm mt-1">
              There are no overlapping free periods for all {selectedList.length} selected items. Try removing one or more from the list.
            </p>
          </div>
        ) : (
          <div className="flex-1 flex flex-col items-center justify-center p-8 text-center select-none">
            <div className="w-12 h-12 rounded-2xl bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE] dark:border-[#2E2A25] flex items-center justify-center text-[#C2410C] mb-3 shadow-xs">
              <Clock className="w-6 h-6" />
            </div>
            <h3 className="font-serif text-lg font-medium text-[#1C1917] dark:text-[#F5F5F4]">
              Find Common Free Slots
            </h3>
            <p className="font-sans text-xs text-[#78716C] dark:text-[#A8A29E] max-w-sm mt-1">
              Use the tab on the left to add individual batches, entire lecture groups, or faculty to your list. Mutual free slots will appear here automatically.
            </p>
          </div>
        )}
      </div>
    </div>
  );
};

export default FreeSlots;
