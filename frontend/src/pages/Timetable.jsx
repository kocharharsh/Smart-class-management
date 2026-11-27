import React, { useState, useEffect, useMemo } from 'react';
import { fetchTimetable, fetchBatchElectives, normalizeBatchId } from '../api';
import SearchableDropdown from '../components/SearchableDropdown';
import GooeyInput from '../components/GooeyInput';
import { 
  YEAR_OPTIONS, 
  getDepartmentsForYear, 
  getOnlyBatchesForDepartment, 
  parseBatchCode 
} from '../batchData';
import { 
  Calendar, 
  RotateCcw, 
  AlertCircle, 
  Check, 
  X, 
  ChevronDown, 
  ChevronUp, 
  ChevronRight,
  ChevronLeft,
  Layers, 
  SlidersHorizontal,
  Maximize2,
  Minimize2,
  Clock
} from 'lucide-react';

const Timetable = () => {
  const [batchInput, setBatchInput] = useState('');
  const [canonicalBatch, setCanonicalBatch] = useState('');
  const [timetable, setTimetable] = useState([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [hasSearched, setHasSearched] = useState(false);

  // UI display & collapse controls
  const [isBatchMinimized, setIsBatchMinimized] = useState(false);
  const [isElectivesTabOpen, setIsElectivesTabOpen] = useState(true);
  const [isElectivesOpen, setIsElectivesOpen] = useState(false);
  const [density, setDensity] = useState('compact'); // 'compact' | 'comfortable'

  // Cascading dropdown states
  const [selectedYear, setSelectedYear] = useState('');
  const [selectedDept, setSelectedDept] = useState('');
  const [selectedBatch, setSelectedBatch] = useState('');

  const [yearInputText, setYearInputText] = useState('');
  const [deptInputText, setDeptInputText] = useState('');
  const [batchInputText, setBatchInputText] = useState('');

  // Department options based on selected Year
  const departmentOptions = useMemo(() => {
    return getDepartmentsForYear(selectedYear);
  }, [selectedYear]);

  // Batch options based on selected Year and Department (strictly practical sub-batches, no whole groups)
  const batchOptions = useMemo(() => {
    return getOnlyBatchesForDepartment(selectedYear, selectedDept);
  }, [selectedYear, selectedDept]);
  
  // Elective structure from backend
  const [currentSemester, setCurrentSemester] = useState(5);
  const [mainBuckets, setMainBuckets] = useState([]);
  const [generalElectives, setGeneralElectives] = useState([]);

  // Exactly TWO options for choosing electives:
  // 1. Main Elective Bucket (Specialization Track)
  // 2. General / Generic Elective
  const [selectedBucket, setSelectedBucket] = useState('');
  const [selectedGeneralElective, setSelectedGeneralElective] = useState('');

  // Modal states
  const [activeModalType, setActiveModalType] = useState(null); // 'MAIN' | 'GENERAL' | null
  const [showFullRoadmap, setShowFullRoadmap] = useState(false);

  // Load saved choices when canonicalBatch changes
  useEffect(() => {
    if (canonicalBatch) {
      try {
        const saved = localStorage.getItem(`elective_choice_${canonicalBatch}`);
        if (saved) {
          const parsed = JSON.parse(saved);
          if (parsed.bucket) setSelectedBucket(parsed.bucket);
          if (parsed.general) setSelectedGeneralElective(parsed.general);
        }
      } catch (e) {
        console.error(e);
      }
    }
  }, [canonicalBatch]);

  // Save choices to localStorage
  useEffect(() => {
    if (canonicalBatch && (selectedBucket || selectedGeneralElective)) {
      localStorage.setItem(
        `elective_choice_${canonicalBatch}`,
        JSON.stringify({ bucket: selectedBucket, general: selectedGeneralElective })
      );
    }
  }, [selectedBucket, selectedGeneralElective, canonicalBatch]);

  // Helper to get active course ID for the selected bucket in the current semester
  const getBucketActiveCourseId = (bucketName, bucketsList = mainBuckets) => {
    if (!bucketName) return null;
    const bucket = bucketsList.find(b => b.bucket_name === bucketName);
    return bucket?.active_course?.course_id || null;
  };

  const handleFetch = async () => {
    if (!batchInput.trim()) return;
    setLoading(true);
    setError('');
    setHasSearched(true);
    
    const norm = normalizeBatchId(batchInput);
    setCanonicalBatch(norm);

    try {
      // 1. Fetch elective options for this batch
      let buckets = [];
      let generals = [];
      let sem = 5;
      try {
        const bInfo = await fetchBatchElectives(norm);
        buckets = bInfo.main_elective_buckets || [];
        generals = bInfo.general_elective_courses || [];
        sem = bInfo.current_semester || 5;

        setMainBuckets(buckets);
        setGeneralElectives(generals);
        setCurrentSemester(sem);
      } catch (err) {
        console.log("No specific electives found or error:", err);
        setMainBuckets([]);
        setGeneralElectives([]);
      }

      // 2. Prepare chosen list based on existing state
      const activeBucketCourse = getBucketActiveCourseId(selectedBucket, buckets);
      const chosenCourses = [activeBucketCourse, selectedGeneralElective].filter(Boolean);

      // 3. Fetch timetable
      const data = await fetchTimetable(norm, chosenCourses);
      setTimetable(data);
      if (data && data.length > 0) {
        setIsBatchMinimized(true);
        if (buckets.length > 0 || generals.length > 0 || data.some(e => e.is_elective)) {
          setIsElectivesTabOpen(true);
        }
      }
    } catch (err) {
      setError(err.message || 'Failed to fetch timetable');
      setTimetable([]);
    } finally {
      setLoading(false);
    }
  };

  // When user changes the Main Elective Bucket
  const handleBucketChange = async (bucketName) => {
    setSelectedBucket(bucketName);
    const activeCourseId = getBucketActiveCourseId(bucketName);
    const chosenCourses = [activeCourseId, selectedGeneralElective].filter(Boolean);

    if (canonicalBatch) {
      try {
        const data = await fetchTimetable(canonicalBatch, chosenCourses);
        setTimetable(data);
      } catch (err) {
        console.error(err);
      }
    }
    setActiveModalType(null);
  };

  // When user changes the General Elective
  const handleGeneralChange = async (courseId) => {
    setSelectedGeneralElective(courseId);
    const activeCourseId = getBucketActiveCourseId(selectedBucket);
    const chosenCourses = [activeCourseId, courseId].filter(Boolean);

    if (canonicalBatch) {
      try {
        const data = await fetchTimetable(canonicalBatch, chosenCourses);
        setTimetable(data);
      } catch (err) {
        console.error(err);
      }
    }
    setActiveModalType(null);
  };

  const handleResetElectives = async () => {
    setSelectedBucket('');
    setSelectedGeneralElective('');
    if (canonicalBatch) {
      localStorage.removeItem(`elective_choice_${canonicalBatch}`);
      try {
        const data = await fetchTimetable(canonicalBatch, []);
        setTimetable(data);
      } catch (err) {
        console.error(err);
      }
    }
  };

  // Dropdown Handlers
  const handleYearSelect = (option) => {
    if (!option) {
      setSelectedYear('');
      setYearInputText('');
      setSelectedDept('');
      setDeptInputText('');
      setSelectedBatch('');
      setBatchInputText('');
      setBatchInput('');
      return;
    }
    const val = String(option.value);
    setSelectedYear(val);
    setYearInputText(val);
    setSelectedDept('');
    setDeptInputText('');
    setSelectedBatch('');
    setBatchInputText('');
    setBatchInput(val);
  };

  const handleYearChange = (text) => {
    setYearInputText(text);
    const trimmed = text.trim();
    if (!trimmed) {
      setSelectedYear('');
      setSelectedDept('');
      setSelectedBatch('');
      setBatchInput('');
      return;
    }
    const match = YEAR_OPTIONS.find(
      opt => opt.value === trimmed || opt.label.toLowerCase() === trimmed.toLowerCase() || opt.searchText.toLowerCase().includes(trimmed.toLowerCase())
    );
    if (match) {
      setSelectedYear(match.value);
      setSelectedDept('');
      setDeptInputText('');
      setSelectedBatch('');
      setBatchInputText('');
      setBatchInput(match.value);
    }
  };

  const handleDeptSelect = (option) => {
    if (!option) {
      setSelectedDept('');
      setDeptInputText('');
      setSelectedBatch('');
      setBatchInputText('');
      setBatchInput(selectedYear);
      return;
    }
    setSelectedDept(option.value);
    setDeptInputText(option.label);
    setSelectedBatch('');
    setBatchInputText('');
    const newPrefix = selectedYear + option.code;
    setBatchInput(newPrefix);
  };

  const handleDeptChange = (text) => {
    setDeptInputText(text);
    const trimmed = text.trim().toUpperCase();
    if (!trimmed) {
      setSelectedDept('');
      setSelectedBatch('');
      setBatchInput(selectedYear);
      return;
    }
    const match = departmentOptions.find(
      d => d.value.toUpperCase() === trimmed || d.code.toUpperCase() === trimmed || d.name.toUpperCase().includes(trimmed)
    );
    if (match) {
      setSelectedDept(match.value);
      setSelectedBatch('');
      setBatchInputText('');
      setBatchInput(selectedYear + match.code);
    }
  };

  const handleBatchSelect = (option) => {
    if (!option) {
      setSelectedBatch('');
      setBatchInputText('');
      const deptObj = departmentOptions.find(d => d.value === selectedDept);
      setBatchInput(selectedYear + (deptObj?.code || ''));
      return;
    }
    setSelectedBatch(option.value);
    setBatchInputText(option.batchNo || option.value);
    setBatchInput(option.value);
  };

  const handleBatchChange = (text) => {
    setBatchInputText(text);
    const trimmed = text.trim().toUpperCase();
    if (!trimmed) {
      setSelectedBatch('');
      return;
    }
    const match = batchOptions.find(
      b => b.value.toUpperCase() === trimmed || b.batchNo.toUpperCase() === trimmed || b.searchText.toUpperCase().includes(trimmed)
    );
    if (match) {
      setSelectedBatch(match.value);
      setBatchInput(match.value);
    } else {
      const deptObj = departmentOptions.find(d => d.value === selectedDept);
      const code = deptObj?.code || '';
      let candidate = trimmed;
      if (!candidate.startsWith(selectedYear)) {
        candidate = `${selectedYear}${code}${trimmed}`;
      }
      setBatchInput(normalizeBatchId(candidate));
    }
  };

  const handleMainBoxChange = (e) => {
    const rawVal = e.target.value.toUpperCase();
    setBatchInput(rawVal);

    if (!rawVal.trim()) {
      setSelectedYear('');
      setYearInputText('');
      setSelectedDept('');
      setDeptInputText('');
      setSelectedBatch('');
      setBatchInputText('');
      return;
    }

    const parsed = parseBatchCode(rawVal);
    if (parsed) {
      if (parsed.year) {
        setSelectedYear(parsed.year);
        setYearInputText(parsed.year);
      }
      if (parsed.branch) {
        setSelectedDept(parsed.branch);
        setDeptInputText(`${parsed.branch} (${parsed.code})`);
      } else {
        setSelectedDept('');
        setDeptInputText('');
      }
      if (parsed.batchCode) {
        setSelectedBatch(parsed.batchCode);
        setBatchInputText(parsed.batchNo || parsed.batchCode);
      } else {
        setSelectedBatch('');
        setBatchInputText('');
      }
    }
  };

  const handleResetAll = () => {
    setSelectedYear('');
    setYearInputText('');
    setSelectedDept('');
    setDeptInputText('');
    setSelectedBatch('');
    setBatchInputText('');
    setBatchInput('');
    setCanonicalBatch('');
    setTimetable([]);
    setError('');
    setIsBatchMinimized(false);
    setIsElectivesTabOpen(true);
    setIsElectivesOpen(false);
    setHasSearched(false);
  };

  const currentBucketObj = mainBuckets.find(b => b.bucket_name === selectedBucket);
  const currentGeneralObj = generalElectives.find(g => g.course_id === selectedGeneralElective);

  // Elective option panel only appears if the loaded timetable actually has elective slots
  const hasElectivesInTimetable = timetable.length > 0 && timetable.some(entry => Boolean(entry.is_elective));

  const getSessionColor = (type, isElective, isChosen, isTwoSlot = false) => {
    if (isElective) {
      if (isChosen) {
        return 'bg-[#C2410C]/15 dark:bg-[#C2410C]/25 border-[#C2410C] text-[#1C1917] dark:text-[#F5F5F4] ring-1 ring-[#C2410C]/40 hover:bg-[#C2410C]/25 dark:hover:bg-[#C2410C]/35 hover:shadow-sm';
      }
      return 'bg-amber-500/10 dark:bg-amber-500/15 border-dashed border-amber-600/60 dark:border-amber-500/70 text-[#1C1917] dark:text-[#F5F5F4] hover:bg-amber-500/20 dark:hover:bg-amber-500/25 hover:border-amber-600 hover:shadow-sm';
    }
    if (isTwoSlot || type === 'P') {
      return 'bg-emerald-50 dark:bg-emerald-950/30 border-emerald-200 dark:border-emerald-900/50 text-[#0D5C46] dark:text-[#34D399]';
    }
    switch (type) {
      case 'L': return 'bg-[#FAF8F5] dark:bg-[#25221F] border-[#EAE5DE] dark:border-[#2E2A25] text-[#1C1917] dark:text-[#F5F5F4]';
      case 'T': return 'bg-amber-50 dark:bg-amber-950/30 border-amber-200 dark:border-amber-900/50 text-[#B45309] dark:text-amber-300';
      case 'P': return 'bg-emerald-50 dark:bg-emerald-950/30 border-emerald-200 dark:border-emerald-900/50 text-[#0D5C46] dark:text-[#34D399]';
      default: return 'bg-[#FAF8F5] dark:bg-[#25221F] border-[#EAE5DE] dark:border-[#2E2A25] text-[#1C1917] dark:text-[#F5F5F4]';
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
    { no: 12, time: '17:10 - 18:00' },
    { no: 13, time: '18:00 - 18:50' },
  ];

  const isLabSession = (entry) => {
    if (!entry) return false;
    const st = (entry.session_type || '').toUpperCase();

    // 1. Explicit practical session
    if (st === 'P' || st === 'LAB' || st === 'PRACTICAL') return true;

    // 2. Duration >= 85 mins indicates a multi-slot lab session
    if (entry.start_time && entry.end_time) {
      try {
        const [sh, sm] = String(entry.start_time).split(':').map(Number);
        const [eh, em] = String(entry.end_time).split(':').map(Number);
        const durMinutes = (eh * 60 + em) - (sh * 60 + sm);
        if (durMinutes >= 85) return true;
      } catch (e) {}
    }

    // A lecture or tutorial is NEVER a practical lab session!
    if (st === 'L' || st === 'T') return false;

    // 3. Course code or name indicates practical lab (e.g. LAB-1, LAB-2, or name contains LAB/PRACTICAL)
    const cid = (entry.course_id || '').toUpperCase();
    const cname = (entry.chosen_course_name || entry.course_name || '').toUpperCase();
    if (cid.startsWith('LAB') || cname.includes('LAB') || cname.includes('PRACTICAL')) return true;

    // 4. Fallback for sessions in computer lab rooms without explicit lecture/tutorial tag
    const room = (entry.classroom_id || '').toUpperCase();
    if (!st && (/^L\d{3}$/.test(room) || /^G20[1-4]$/.test(room) || room.startsWith('CAD') || room.startsWith('APC'))) {
      return true;
    }

    return false;
  };

  const getCellData = (day, slotNo) => {
    const matches = timetable.filter(entry => entry.day_of_week === day && entry.slot_no === slotNo);
    if (matches.length === 0) return null;

    // Priority 1: User explicitly chose this elective course
    const chosenMatches = matches.filter(e => e.is_chosen);
    if (chosenMatches.length > 0) {
      // If any chosen match is a lab / practical session, prefer the practical!
      const practicalChosen = chosenMatches.find(e => isLabSession(e));
      if (practicalChosen) return practicalChosen;
      return chosenMatches[0];
    }

    // Priority 2: Non-elective sessions
    const nonElec = matches.filter(e => !e.is_elective);
    if (nonElec.length > 0) {
      // Check if these are switching labs (multiple practicals for the batch)
      const practicals = nonElec.filter(e => isLabSession(e));
      if (practicals.length > 1 && practicals.some(e => e.status)) {
        return {
          ...practicals[0],
          switchingSessions: practicals
        };
      }
      if (practicals.length === 1) return practicals[0];
      return nonElec[0];
    }

    // Priority 3: All matches are electives, none is chosen.
    // If the user has already chosen their elective for this category,
    // do NOT show unchosen electives (e.g. Finance & Derivative if Cloud Computing is chosen)!
    const unchosenElecs = matches.filter(e => e.is_elective && !e.is_chosen);
    const hasUnchosenMain = unchosenElecs.some(e => e.elective_type === 'MAIN');
    const hasUnchosenGeneral = unchosenElecs.some(e => e.elective_type === 'GENERAL');

    // If user has chosen a main elective bucket and these are unchosen MAIN electives, hide them!
    if (selectedBucket && hasUnchosenMain && !hasUnchosenGeneral) {
      return null;
    }
    // If user has chosen a general elective and these are unchosen GENERAL electives, hide them!
    if (selectedGeneralElective && hasUnchosenGeneral && !hasUnchosenMain) {
      return null;
    }
    // If both are selected, hide all unchosen electives!
    if (selectedBucket && selectedGeneralElective) {
      return null;
    }

    // If the user hasn't selected their elective yet, ONLY show a generic prompt
    // if multiple electives meet at this slot (common elective period)
    if (unchosenElecs.length > 1) {
      const isMain = unchosenElecs.some(e => e.elective_type === 'MAIN');
      return {
        ...unchosenElecs[0],
        course_name: isMain ? 'Elective (Click to choose)' : 'General Elective (Click to choose)',
        chosen_course_name: null,
        is_placeholder: true
      };
    }

    // For single isolated unchosen elective classes (like Finance on Wed slot 12),
    // never show them when not selected!
    return null;
  };

  const renderTable = () => {
    const spannedCells = new Set();

    return (
      <div className="flex-1 min-h-0 w-full h-full flex flex-col overflow-hidden">
        {/* Compact Timetable Header / Toolbar */}
        <div className="h-7 px-2.5 border-b border-[#EAE5DE] dark:border-[#2E2A25] flex items-center justify-between shrink-0 bg-[#FAF8F5]/60 dark:bg-[#25221F]/60 text-xs font-sans">
          <div className="flex items-center gap-2">
            <h3 className="font-serif text-xs sm:text-sm font-semibold tracking-tight text-[#1C1917] dark:text-[#F5F5F4]">
              Weekly Timetable
            </h3>
            <span className="text-[10px] text-[#78716C] dark:text-[#A8A29E] font-mono">
              {canonicalBatch}
            </span>
          </div>

          <div className="flex items-center gap-3 text-[10px] font-sans">
            {/* Color Legend */}
            <div className="hidden sm:flex items-center gap-2.5 text-[#78716C] dark:text-[#A8A29E]">
              <span className="inline-flex items-center gap-1">
                <span className="w-1.5 h-1.5 rounded-full bg-[#1C1917] dark:bg-white/80" /> L
              </span>
              <span className="inline-flex items-center gap-1">
                <span className="w-1.5 h-1.5 rounded-full bg-[#0D5C46]" /> P
              </span>
              <span className="inline-flex items-center gap-1">
                <span className="w-1.5 h-1.5 rounded-full bg-[#B45309]" /> T
              </span>
              {hasElectivesInTimetable && (
                <span className="inline-flex items-center gap-1">
                  <span className="w-1.5 h-1.5 rounded-full bg-[#C2410C]" /> Elective
                </span>
              )}
            </div>

            {hasElectivesInTimetable && (
              <button
                type="button"
                onClick={() => setIsElectivesTabOpen(prev => !prev)}
                className={`text-[10px] font-sans font-medium px-2 py-0.5 rounded-md border transition-all flex items-center gap-1.5 cursor-pointer ${
                  isElectivesTabOpen 
                    ? 'bg-[#C2410C] text-white border-[#C2410C] shadow-2xs' 
                    : 'bg-[#FAF8F5] dark:bg-[#25221F] border-[#EAE5DE] dark:border-[#2E2A25] text-[#C2410C] hover:border-[#C2410C]/50'
                }`}
                title="Toggle Electives Selection Tab"
              >
                <SlidersHorizontal className="w-3 h-3" />
                <span>Electives</span>
                {(selectedBucket || selectedGeneralElective) && (
                  <span className={`w-1.5 h-1.5 rounded-full ${isElectivesTabOpen ? 'bg-white' : 'bg-[#C2410C]'}`} />
                )}
              </button>
            )}
          </div>
        </div>

        {/* Fit-to-Screen Grid with Exact Vertical Boundary */}
        <div className="flex-1 min-h-0 w-full overflow-hidden flex flex-col">
          <table className="w-full h-full text-xs text-left border-collapse table-fixed select-none">
            <thead className="h-5.5 bg-[#FAF8F5] dark:bg-[#25221F] border-b border-[#EAE5DE] dark:border-[#2E2A25] shrink-0">
              <tr>
                <th className="w-14 sm:w-16 px-1 text-center font-sans font-bold text-[#1C1917] dark:text-[#F5F5F4] uppercase text-[10px] sm:text-xs tracking-wider border-r border-[#EAE5DE] dark:border-[#2E2A25]">
                  Slot
                </th>
                {days.map(day => (
                  <th key={day} className="w-1/5 px-1 text-center font-sans font-bold text-[#1C1917] dark:text-[#F5F5F4] uppercase text-[10px] sm:text-xs tracking-wider border-r border-[#EAE5DE] dark:border-[#2E2A25] last:border-r-0">
                    {day}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody className="divide-y divide-[#EAE5DE] dark:divide-[#2E2A25]">
              {slots.map(slot => (
                <tr 
                  key={slot.no} 
                  style={{ height: 'calc((100% - 22px) / 13)' }}
                  className="h-[calc((100%-22px)/13)] hover:bg-[#FAF8F5]/30 dark:hover:bg-[#25221F]/20 transition-colors"
                >
                  <td className="w-14 sm:w-16 p-0.5 font-mono border-r border-[#EAE5DE] dark:border-[#2E2A25] bg-[#FAF8F5]/60 dark:bg-[#25221F]/60 text-center align-middle h-full">
                    <div className="h-full flex flex-col items-center justify-center leading-tight">
                      <span className="font-extrabold text-[#1C1917] dark:text-[#F5F5F4] block text-xs sm:text-[13px]">P{slot.no}</span>
                      <span className="text-[9.5px] sm:text-[10px] font-mono font-bold text-[#78716C] dark:text-[#A8A29E] opacity-90 block">{slot.time.split(' - ')[0]}</span>
                    </div>
                  </td>
                  {days.map(day => {
                    const cellKey = `${day}-${slot.no}`;
                    if (spannedCells.has(cellKey)) {
                      return null;
                    }

                    const cell = getCellData(day, slot.no);
                    if (cell) {
                      const isTwoSlot = isLabSession(cell) && slot.no < 13;
                      if (isTwoSlot) {
                        spannedCells.add(`${day}-${slot.no + 1}`);
                      }

                      const isElec = Boolean(cell.is_elective);
                      const isChosen = Boolean(cell.is_chosen);
                      const isMainElec = cell.elective_type === 'MAIN';
                      const sessionType = (cell.session_type || 'L').toUpperCase();
                      const isLab = sessionType === 'P' || sessionType === 'LAB' || isTwoSlot;

                      let badgeText = isLab ? 'P' : sessionType;
                      let displayTitle = cell.course_name || cell.course_id;

                      if (isElec) {
                        badgeText = isMainElec ? (isTwoSlot ? 'Elective Lab' : 'Elective') : (isTwoSlot ? 'Gen Elective Lab' : 'General Elective');
                        displayTitle = isChosen ? (cell.chosen_course_name || cell.course_name) : cell.course_name;
                      }

                      return (
                        <td 
                          key={cellKey} 
                          rowSpan={isTwoSlot ? 2 : 1} 
                          className="p-0.5 border-r border-[#EAE5DE] dark:border-[#2E2A25] last:border-r-0 text-center align-top relative group h-full overflow-hidden"
                        >
                          <div 
                            onClick={() => {
                              if (isElec) {
                                setActiveModalType(isMainElec ? 'MAIN' : 'GENERAL');
                              }
                            }}
                            title={isElec ? 'Click to change this elective' : undefined}
                            className={`h-full w-full px-1.5 py-0.5 rounded-lg border flex flex-col justify-between overflow-hidden ${getSessionColor(cell.session_type, isElec, isChosen, isTwoSlot)} shadow-2xs transition-all ${
                              isElec 
                                ? 'cursor-pointer hover:ring-2 hover:ring-[#C2410C] hover:scale-[1.01]' 
                                : 'cursor-default'
                            }`}
                          >
                            <div className="flex items-center justify-between text-[8.5px] sm:text-[9.5px] leading-none mb-0.5">
                              <span className={`font-bold uppercase tracking-wider truncate max-w-[55%] text-left text-[9px] sm:text-[10px] ${
                                isElec 
                                  ? (isChosen ? 'text-[#C2410C] dark:text-[#FDBA74]' : 'text-amber-700 dark:text-amber-400') 
                                  : ''
                              }`}>
                                {badgeText}
                              </span>
                              <div className="flex items-center gap-1 shrink-0">
                                {isElec && (
                                  <span 
                                    className={`inline-flex items-center gap-0.5 px-1 py-0.5 rounded text-[7.5px] sm:text-[8px] font-bold uppercase transition-all shadow-2xs ${
                                      isChosen 
                                        ? 'bg-[#C2410C] text-white hover:bg-[#9A3412]' 
                                        : 'bg-amber-600 dark:bg-amber-500 text-white dark:text-stone-900 animate-pulse'
                                    }`}
                                    title="Click to change elective"
                                  >
                                    <SlidersHorizontal className="w-2 h-2" />
                                    <span>Change</span>
                                  </span>
                                )}
                                <span className="font-mono font-bold text-[8.5px] sm:text-[9.5px] px-1.5 py-0.2 rounded bg-white/90 dark:bg-[#25221F] border border-[#EAE5DE] dark:border-[#2E2A25]">
                                  {cell.classroom_id || 'TBD'}
                                </span>
                              </div>
                            </div>

                            <div className={`font-serif font-semibold text-[11.5px] sm:text-[13px] leading-snug truncate text-left ${isChosen ? 'text-[#1C1917] dark:text-white' : 'text-[#1C1917] dark:text-[#F5F5F4]'}`} title={displayTitle}>
                              {displayTitle}
                            </div>

                            {cell.switchingSessions && cell.switchingSessions.length > 1 ? (
                              <div className="flex flex-col gap-0.5 pt-0.5 text-[8.5px] sm:text-[9px] text-[#78716C] dark:text-[#A8A29E] border-t border-black/5 dark:border-white/5">
                                {cell.switchingSessions.map((s, idx) => (
                                  <div key={idx} className="flex items-center justify-between text-[8px] leading-tight">
                                    <span className="font-semibold text-amber-700 dark:text-amber-400">
                                      {s.status === 'First Week' ? 'W1' : (s.status === 'Second Week' ? 'W2' : s.status)}:
                                    </span>
                                    <span className="font-mono font-bold">{s.classroom_id || 'TBD'}</span>
                                    <span className="truncate max-w-[55%]">{s.faculty_name || s.faculty_code || ''}</span>
                                  </div>
                                ))}
                              </div>
                            ) : (
                              <div className="flex items-center justify-between text-[8.5px] sm:text-[9.5px] text-[#78716C] dark:text-[#A8A29E] leading-none pt-0.5">
                                <span className="truncate max-w-[70%] text-left font-medium text-[#1C1917]/85 dark:text-[#F5F5F4]/85">
                                  {cell.faculty_name || cell.faculty_code ? (
                                    <span className="inline-flex items-center gap-1">
                                      <span className="opacity-60 text-[7.5px] sm:text-[8px] uppercase font-sans">Fac:</span>
                                      <span className="font-mono font-bold">{cell.faculty_name || cell.faculty_code}</span>
                                    </span>
                                  ) : ''}
                                </span>
                                {cell.status && (
                                  <span className="text-[7.5px] sm:text-[8px] px-1 py-0.2 rounded font-medium bg-amber-500/10 text-amber-700 dark:text-amber-400">
                                    {cell.status}
                                  </span>
                                )}
                                {isElec && isChosen && (
                                  <span className="text-[#C2410C] dark:text-[#FDBA74] font-bold text-[8px] sm:text-[8.5px]">
                                    Selected
                                  </span>
                                )}
                              </div>
                            )}
                          </div>
                        </td>
                      );
                    } else {
                      return (
                        <td key={cellKey} className="p-0.5 border-r border-[#EAE5DE] dark:border-[#2E2A25] last:border-r-0 text-center align-middle h-full">
                          <div className="h-full w-full min-h-[30px] rounded-md flex items-center justify-center opacity-0 hover:opacity-100 transition-opacity bg-[#FAF8F5]/30 dark:bg-[#25221F]/20">
                            <span className="text-[8px] text-[#78716C]/60 dark:text-[#A8A29E]/60">Free</span>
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
    <div className="h-full w-full flex flex-row gap-2 overflow-hidden overflow-x-hidden relative">
      {/* 1. Left Batch Selection Tab: Collapsed slim vertical bar or Expanded form */}
      {isBatchMinimized && timetable.length > 0 ? (
        <div 
          onClick={() => setIsBatchMinimized(false)}
          className="w-10 sm:w-11 shrink-0 h-full bg-white dark:bg-[#1E1B18] rounded-2xl border border-[#EAE5DE] dark:border-[#2E2A25] shadow-xs flex flex-col items-center justify-between py-3 cursor-pointer hover:border-[#C2410C]/60 hover:shadow-md transition-all group select-none"
          title="Click to open batch selection tab"
        >
          <div className="p-1.5 rounded-lg bg-[#FAF8F5] dark:bg-[#25221F] text-[#C2410C] group-hover:scale-110 transition-transform">
            <Calendar className="w-4 h-4" />
          </div>

          <div className="flex-1 flex items-center justify-center py-2">
            <span className="font-serif font-bold text-xs tracking-wider text-[#1C1917] dark:text-[#F5F5F4] [writing-mode:vertical-rl] rotate-180 uppercase">
              {canonicalBatch || batchInput}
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
              <Calendar className="w-4 h-4 text-[#C2410C]" />
              Batch Selection
            </h2>
            <div className="flex items-center gap-1">
              {timetable.length > 0 && (
                <button
                  type="button"
                  onClick={() => setIsBatchMinimized(true)}
                  className="p-1 text-[#78716C] dark:text-[#A8A29E] hover:text-[#1C1917] dark:hover:text-[#F5F5F4] rounded-lg hover:bg-[#FAF8F5] dark:hover:bg-[#25221F] transition-colors cursor-pointer"
                  title="Collapse Tab"
                >
                  <ChevronLeft className="w-4 h-4" />
                </button>
              )}
              {(selectedYear || selectedDept || selectedBatch || batchInput) && (
                <button
                  type="button"
                  onClick={handleResetAll}
                  className="p-1 text-[#78716C] dark:text-[#A8A29E] hover:text-[#B91C1C] rounded-lg hover:bg-red-50 dark:hover:bg-red-950/20 transition-colors cursor-pointer"
                  title="Reset all inputs"
                >
                  <RotateCcw className="w-3.5 h-3.5" />
                </button>
              )}
            </div>
          </div>

          {/* Form inputs */}
          <div className="space-y-3 flex-1 overflow-y-auto overflow-x-hidden pr-0.5">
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
                id="batch-select"
                label="3. Batch No"
                placeholder="e.g. 1A, 1B..."
                value={selectedBatch}
                displayValue={batchInputText}
                options={batchOptions}
                onChange={handleBatchChange}
                onSelect={handleBatchSelect}
              />
            )}

            <div>
              <label className="block text-xs font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1 font-sans">
                Whole Batch Code
              </label>
              <GooeyInput 
                id="batch-code-input"
                type="text" 
                value={batchInput}
                onChange={handleMainBoxChange}
                onKeyDown={(e) => e.key === 'Enter' && handleFetch()}
                placeholder="e.g. 1A11, 3C11, 3Q1B"
                inputClassName="font-bold tracking-wide uppercase text-xs py-2"
                suffix={
                  batchInput && normalizeBatchId(batchInput) !== batchInput.toUpperCase() ? (
                    <span className="text-[10px] font-bold text-[#C2410C] bg-[#C2410C]/10 px-1.5 py-0.5 rounded-md border border-[#C2410C]/20 pointer-events-none">
                      → {normalizeBatchId(batchInput)}
                    </span>
                  ) : null
                }
              />
            </div>

            {/* Load Button */}
            <button 
              onClick={handleFetch}
              disabled={loading || !batchInput.trim()}
              className="w-full py-2 bg-[#C2410C] hover:bg-[#9A3412] active:scale-[0.98] disabled:opacity-50 disabled:cursor-not-allowed text-white font-medium text-xs rounded-lg transition-all shadow-[0_2px_8px_rgba(194,65,12,0.2)] flex items-center justify-center gap-2 cursor-pointer font-sans selection:bg-white selection:text-[#C2410C]"
            >
              {loading ? (
                <>
                  <div className="w-3.5 h-3.5 border-2 border-white/30 border-t-white rounded-full animate-spin"></div>
                  <span>Loading...</span>
                </>
              ) : (
                <>
                  <Calendar className="w-3.5 h-3.5" />
                  <span>Load Timetable</span>
                </>
              )}
            </button>

            {error && (
              <div className="p-2.5 bg-red-50 dark:bg-red-950/40 text-[#B91C1C] dark:text-red-400 text-xs rounded-xl border border-red-200/60 dark:border-red-900/50 flex items-center gap-2 font-sans">
                <AlertCircle className="w-3.5 h-3.5 shrink-0" />
                <span>{error}</span>
              </div>
            )}
          </div>
        </div>
      )}

      {/* 2. Dedicated Separate Elective Selection Tab */}
      {timetable.length > 0 && hasElectivesInTimetable && (mainBuckets.length > 0 || generalElectives.length > 0) && (
        isElectivesTabOpen ? (
          <div className="w-72 sm:w-80 shrink-0 h-full bg-white dark:bg-[#1E1B18] rounded-2xl border border-[#EAE5DE] dark:border-[#2E2A25] shadow-[0_4px_20px_rgba(0,0,0,0.03)] p-3.5 flex flex-col justify-between overflow-x-hidden overflow-y-auto animate-in fade-in slide-in-from-left duration-200 z-10 space-y-3">
            {/* Header */}
            <div className="flex items-center justify-between pb-2 border-b border-[#EAE5DE] dark:border-[#2E2A25]">
              <div className="flex items-center gap-2">
                <SlidersHorizontal className="w-4 h-4 text-[#C2410C]" />
                <h2 className="font-serif text-sm font-semibold tracking-tight text-[#1C1917] dark:text-[#F5F5F4]">
                  Electives (Sem {currentSemester})
                </h2>
              </div>
              <div className="flex items-center gap-1">
                {(selectedBucket || selectedGeneralElective) && (
                  <button 
                    type="button"
                    onClick={handleResetElectives}
                    className="p-1 text-[#78716C] dark:text-[#A8A29E] hover:text-[#B91C1C] rounded-lg hover:bg-red-50 dark:hover:bg-red-950/20 transition-colors cursor-pointer"
                    title="Reset elective choices"
                  >
                    <RotateCcw className="w-3.5 h-3.5" />
                  </button>
                )}
                <button
                  type="button"
                  onClick={() => setIsElectivesTabOpen(false)}
                  className="p-1 text-[#78716C] dark:text-[#A8A29E] hover:text-[#1C1917] dark:hover:text-[#F5F5F4] rounded-lg hover:bg-[#FAF8F5] dark:hover:bg-[#25221F] transition-colors cursor-pointer"
                  title="Collapse Electives Tab"
                >
                  <ChevronLeft className="w-4 h-4" />
                </button>
              </div>
            </div>

            {/* Elective Dropdowns */}
            <div className="space-y-3.5 flex-1 overflow-y-auto overflow-x-hidden pr-0.5">
              {/* Specialization Track */}
              {mainBuckets.length > 0 && (
                <div className="space-y-1.5">
                  <div className="flex items-center justify-between">
                    <label className="text-xs font-semibold font-sans text-[#1C1917] dark:text-[#F5F5F4]">
                      1. Elective (Specialization Track)
                    </label>
                    {selectedBucket && (
                      <span className="text-[10px] text-[#C2410C] dark:text-[#FDBA74] font-semibold">
                        Active
                      </span>
                    )}
                  </div>
                  <select
                    value={selectedBucket}
                    onChange={(e) => handleBucketChange(e.target.value)}
                    className="w-full text-xs font-sans py-2 px-2.5 bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE] dark:border-[#2E2A25] rounded-xl outline-none text-[#1C1917] dark:text-[#F5F5F4] focus:ring-2 focus:ring-[#C2410C]/20 focus:border-[#C2410C] transition-all truncate"
                  >
                    <option value="">Choose Elective Track...</option>
                    {mainBuckets.map(b => (
                      <option key={b.bucket_name} value={b.bucket_name}>{b.bucket_name}</option>
                    ))}
                  </select>
                  {currentBucketObj?.active_course && (
                    <div className="p-2 rounded-lg bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE]/80 dark:border-[#2E2A25] text-[11px] font-sans">
                      <span className="text-[#78716C] dark:text-[#A8A29E] block text-[10px]">Sem {currentSemester} Course:</span>
                      <span className="font-serif font-medium text-[#1C1917] dark:text-[#F5F5F4] block truncate">
                        {currentBucketObj.active_course.course_id} — {currentBucketObj.active_course.course_name}
                      </span>
                    </div>
                  )}
                </div>
              )}

              {/* General Elective */}
              {generalElectives.length > 0 && (
                <div className="space-y-1.5">
                  <div className="flex items-center justify-between">
                    <label className="text-xs font-semibold font-sans text-[#1C1917] dark:text-[#F5F5F4]">
                      2. General Elective (GE / OEC)
                    </label>
                    {selectedGeneralElective && (
                      <span className="text-[10px] text-[#C2410C] dark:text-[#FDBA74] font-semibold">
                        Active
                      </span>
                    )}
                  </div>
                  <select
                    value={selectedGeneralElective}
                    onChange={(e) => handleGeneralChange(e.target.value)}
                    className="w-full text-xs font-sans py-2 px-2.5 bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE] dark:border-[#2E2A25] rounded-xl outline-none text-[#1C1917] dark:text-[#F5F5F4] focus:ring-2 focus:ring-[#C2410C]/20 focus:border-[#C2410C] transition-all truncate"
                  >
                    <option value="">Choose General Elective...</option>
                    {generalElectives.map(c => (
                      <option key={c.course_id} value={c.course_id}>
                        {c.course_id} - {c.course_name}
                      </option>
                    ))}
                  </select>
                  {currentGeneralObj && (
                    <div className="p-2 rounded-lg bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE]/80 dark:border-[#2E2A25] text-[11px] font-sans">
                      <span className="text-[#78716C] dark:text-[#A8A29E] block text-[10px]">Enrolled Course:</span>
                      <span className="font-serif font-medium text-[#1C1917] dark:text-[#F5F5F4] block truncate">
                        {currentGeneralObj.course_id} — {currentGeneralObj.course_name}
                      </span>
                    </div>
                  )}
                </div>
              )}
            </div>

            {/* Done / Collapse Button */}
            <button
              type="button"
              onClick={() => setIsElectivesTabOpen(false)}
              className="w-full py-1.5 px-3 bg-[#FAF8F5] dark:bg-[#25221F] hover:bg-[#EAE5DE]/60 dark:hover:bg-[#2E2A25] border border-[#EAE5DE] dark:border-[#2E2A25] text-[#1C1917] dark:text-[#F5F5F4] text-xs font-sans font-medium rounded-xl transition-all flex items-center justify-center gap-1.5 cursor-pointer"
            >
              <span>Done & Collapse</span>
              <ChevronLeft className="w-3.5 h-3.5 text-[#78716C]" />
            </button>
          </div>
        ) : (
          /* Collapsed slim vertical strip for Electives */
          <div 
            onClick={() => setIsElectivesTabOpen(true)}
            className="w-10 sm:w-11 shrink-0 h-full bg-white dark:bg-[#1E1B18] rounded-2xl border border-[#EAE5DE] dark:border-[#2E2A25] shadow-xs flex flex-col items-center justify-between py-3 cursor-pointer hover:border-[#C2410C]/60 hover:shadow-md transition-all group select-none"
            title="Click to open Elective Selection tab"
          >
            <div className="p-1.5 rounded-lg bg-[#FAF8F5] dark:bg-[#25221F] text-[#C2410C] group-hover:scale-110 transition-transform relative">
              <SlidersHorizontal className="w-4 h-4" />
              {(selectedBucket || selectedGeneralElective) && (
                <span className="absolute -top-0.5 -right-0.5 w-2 h-2 rounded-full bg-[#C2410C] ring-2 ring-white dark:ring-[#1E1B18]" />
              )}
            </div>

            <div className="flex-1 flex items-center justify-center py-2">
              <span className="font-serif font-bold text-xs tracking-wider text-[#1C1917] dark:text-[#F5F5F4] [writing-mode:vertical-rl] rotate-180 uppercase">
                Electives
              </span>
            </div>

            <div className="flex flex-col items-center gap-1.5">
              <span className="text-[9px] font-sans text-[#78716C] dark:text-[#A8A29E] [writing-mode:vertical-rl] rotate-180">
                Edit
              </span>
              <ChevronRight className="w-3.5 h-3.5 text-[#78716C] dark:text-[#A8A29E] group-hover:translate-x-0.5 group-hover:text-[#C2410C] transition-all" />
            </div>
          </div>
        )
      )}

      {/* 3. Right Side Results Display */}
      <div className="flex-1 min-w-0 h-full flex flex-col bg-white dark:bg-[#1E1B18] rounded-2xl border border-[#EAE5DE] dark:border-[#2E2A25] shadow-xs overflow-hidden">
        {loading ? (
          <div className="flex-1 flex items-center justify-center">
            <div className="w-8 h-8 border-3 border-[#C2410C]/20 border-t-[#C2410C] rounded-full animate-spin" />
          </div>
        ) : timetable.length > 0 ? (
          renderTable()
        ) : hasSearched && !error ? (
          <div className="flex-1 flex flex-col items-center justify-center p-8 text-center select-none">
            <div className="w-12 h-12 rounded-2xl bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE] dark:border-[#2E2A25] flex items-center justify-center text-[#78716C] mb-3 shadow-xs">
              <Calendar className="w-6 h-6" />
            </div>
            <h3 className="font-serif text-lg font-medium text-[#1C1917] dark:text-[#F5F5F4]">
              No Scheduled Classes
            </h3>
            <p className="font-sans text-xs text-[#78716C] dark:text-[#A8A29E] max-w-sm mt-1">
              No classes are currently scheduled for batch <span className="font-semibold text-[#1C1917] dark:text-[#F5F5F4]">{canonicalBatch || batchInput}</span> in the database.
            </p>
          </div>
        ) : (
          <div className="flex-1 flex flex-col items-center justify-center p-8 text-center select-none">
            <div className="w-12 h-12 rounded-2xl bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE] dark:border-[#2E2A25] flex items-center justify-center text-[#C2410C] mb-3 shadow-xs">
              <Calendar className="w-6 h-6" />
            </div>
            <h3 className="font-serif text-lg font-medium text-[#1C1917] dark:text-[#F5F5F4]">
              Select Batch to View Timetable
            </h3>
            <p className="font-sans text-xs text-[#78716C] dark:text-[#A8A29E] max-w-sm mt-1">
              Use the tab on the left to choose your Year, Department, and Batch. Once confirmed, your full weekly schedule will display here.
            </p>
          </div>
        )}
      </div>

      {/* Modal for Selecting Elective Directly from Slot */}
      {activeModalType && (
        <div className="fixed inset-0 z-50 bg-black/50 backdrop-blur-xs flex items-center justify-center p-4 animate-in fade-in duration-200">
          <div className="bg-white dark:bg-[#1E1B18] rounded-2xl max-w-lg w-full p-6 shadow-2xl border border-[#EAE5DE] dark:border-[#2E2A25] space-y-4">
            <div className="flex items-start justify-between">
              <div>
                <span className="text-[10px] font-bold font-sans uppercase tracking-wider text-[#C2410C] dark:text-[#FDBA74] bg-[#C2410C]/10 dark:bg-[#C2410C]/25 px-2 py-0.5 rounded-full border border-[#C2410C]/20">
                  {activeModalType === 'MAIN' ? 'Elective' : 'General Elective'}
                </span>
                <h3 className="font-serif text-lg font-medium tracking-tight text-[#1C1917] dark:text-[#F5F5F4] mt-1.5">
                  {activeModalType === 'MAIN' ? 'Select Elective Track' : 'Select General Elective'}
                </h3>
                <p className="font-sans text-xs text-[#78716C] dark:text-[#A8A29E]">
                  {activeModalType === 'MAIN' 
                    ? 'Pick your elective track to automatically update this and related course periods.' 
                    : 'Choose your enrolled general elective course.'}
                </p>
              </div>
              <button 
                onClick={() => setActiveModalType(null)}
                className="text-[#78716C] hover:text-[#1C1917] dark:hover:text-[#F5F5F4] p-1 rounded-md"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <div className="max-h-80 overflow-y-auto space-y-2 pr-1">
              {activeModalType === 'MAIN' ? (
                mainBuckets.map(bucket => {
                  const isSelected = selectedBucket === bucket.bucket_name;
                  return (
                    <button
                      key={bucket.bucket_name}
                      onClick={() => handleBucketChange(bucket.bucket_name)}
                      className={`w-full text-left p-3 rounded-xl border text-xs flex items-center justify-between transition-all font-sans ${
                        isSelected 
                          ? 'border-[#C2410C] bg-[#C2410C]/10 dark:bg-[#C2410C]/25 text-[#1C1917] dark:text-white ring-1 ring-[#C2410C]/40 font-bold' 
                          : 'border-[#EAE5DE] dark:border-[#2E2A25] hover:border-[#C2410C]/40 hover:bg-[#FAF8F5] dark:hover:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4]'
                      }`}
                    >
                      <div>
                        <div className="font-serif font-medium text-[#1C1917] dark:text-white text-xs">
                          {bucket.bucket_name}
                        </div>
                        {bucket.active_course && (
                          <span className="text-[11px] text-[#C2410C] dark:text-[#FED7AA] font-medium block mt-0.5">
                            Sem {currentSemester}: {bucket.active_course.course_id} - {bucket.active_course.course_name}
                          </span>
                        )}
                      </div>
                      {isSelected && (
                        <span className="bg-[#C2410C] text-white px-2 py-0.5 rounded text-[10px] font-bold flex items-center gap-1 shadow-2xs">
                          <Check className="w-3.5 h-3.5" /> Selected
                        </span>
                      )}
                    </button>
                  );
                })
              ) : (
                generalElectives.map(c => {
                  const isSelected = selectedGeneralElective === c.course_id;
                  return (
                    <button
                      key={c.course_id}
                      onClick={() => handleGeneralChange(c.course_id)}
                      className={`w-full text-left p-3 rounded-xl border text-xs flex items-center justify-between transition-all font-sans ${
                        isSelected 
                          ? 'border-[#C2410C] bg-[#C2410C]/10 dark:bg-[#C2410C]/25 text-[#1C1917] dark:text-white ring-1 ring-[#C2410C]/40 font-bold' 
                          : 'border-[#EAE5DE] dark:border-[#2E2A25] hover:border-[#C2410C]/40 hover:bg-[#FAF8F5] dark:hover:bg-[#25221F] text-[#1C1917] dark:text-[#F5F5F4]'
                      }`}
                    >
                      <div>
                        <div className="flex items-center gap-2">
                          <span className="font-mono font-bold text-[#C2410C] dark:text-[#FED7AA] bg-[#C2410C]/10 dark:bg-[#C2410C]/30 px-1.5 py-0.5 rounded text-[10px] border border-[#C2410C]/20">
                            {c.course_id}
                          </span>
                          <span className="font-serif font-medium text-[#1C1917] dark:text-white">{c.course_name}</span>
                        </div>
                      </div>
                      {isSelected && (
                        <span className="bg-[#C2410C] text-white px-2 py-0.5 rounded text-[10px] font-bold flex items-center gap-1 shadow-2xs">
                          <Check className="w-3.5 h-3.5" /> Selected
                        </span>
                      )}
                    </button>
                  );
                })
              )}
            </div>

            <div className="flex justify-end pt-2 border-t border-[#EAE5DE] dark:border-[#2E2A25]">
              <button
                onClick={() => setActiveModalType(null)}
                className="px-4 py-2 bg-[#FAF8F5] dark:bg-[#25221F] hover:border-[#C2410C] border border-[#EAE5DE] dark:border-[#2E2A25] text-[#1C1917] dark:text-[#F5F5F4] text-xs font-semibold rounded-lg transition-all"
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
