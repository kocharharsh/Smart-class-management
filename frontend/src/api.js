let API_BASE_URL = import.meta.env.VITE_API_URL || 'http://localhost:8001';

export async function getApiBaseUrl() {
  if (import.meta.env.VITE_API_URL) return import.meta.env.VITE_API_URL;
  
  // Try current API_BASE_URL first
  try {
    const res = await fetch(`${API_BASE_URL}/health`, { method: 'GET', signal: AbortSignal.timeout(400) });
    if (res.ok) {
      const data = await res.json().catch(() => ({}));
      if (data.app === 'class_manager' || data.status === 'healthy') return API_BASE_URL;
    }
  } catch (e) {}

  // Alternate port fallback (try 8001 or 8000)
  const altUrl = API_BASE_URL.includes('8001') ? 'http://localhost:8000' : 'http://localhost:8001';
  try {
    const res = await fetch(`${altUrl}/health`, { method: 'GET', signal: AbortSignal.timeout(400) });
    if (res.ok) {
      const data = await res.json().catch(() => ({}));
      if (data.app === 'class_manager' || data.status === 'healthy') {
        API_BASE_URL = altUrl;
        return API_BASE_URL;
      }
    }
  } catch (e) {}

  return API_BASE_URL;
}

const REVERSE_BRANCH_MAP = {
  COPC: 'Q',
  COSE: 'P',
  COBS: 'R',
  AIML: 'X',
  COE: 'C',
  ENC: 'O',
  ELE: 'D',
  EIC: 'E',
  ECE: 'F',
  MEE: 'H',
  MEC: 'I',
  CHE: 'A',
  CIE: 'B',
  BT: 'G',
  BME: 'J',
  EVD: 'V',
  EEC: 'S',
  CCA: 'U',
};

export function normalizeBatchId(batchId) {
  if (!batchId) return '';
  let trimmed = batchId.trim().toUpperCase();

  // 1. Replace multi-letter branch abbreviations with single letter codes
  for (const [branch, code] of Object.entries(REVERSE_BRANCH_MAP)) {
    if (trimmed.includes(branch)) {
      trimmed = trimmed.replace(branch, code);
      break;
    }
  }

  // 2. If length >= 4 and the last character is a digit (1 -> A, 2 -> B, etc.)
  if (trimmed.length >= 4 && /[1-9]/.test(trimmed.slice(-1))) {
    const digit = parseInt(trimmed.slice(-1), 10);
    if (digit >= 1 && digit <= 26) {
      const subSecChar = String.fromCharCode('A'.charCodeAt(0) + digit - 1);
      trimmed = trimmed.slice(0, -1) + subSecChar;
    }
  }
  return trimmed;
}

export async function fetchTimetable(batchId, electives = []) {
  const normId = normalizeBatchId(batchId);
  const baseUrl = await getApiBaseUrl();
  let url = `${baseUrl}/timetable/${encodeURIComponent(normId)}`;
  if (electives && electives.length > 0) {
    const elecParam = electives.filter(Boolean).join(',');
    if (elecParam) {
      url += `?electives=${encodeURIComponent(elecParam)}`;
    }
  }
  const response = await fetch(url);
  if (!response.ok) {
    const errData = await response.json().catch(() => ({}));
    throw new Error(errData.detail || 'Failed to fetch timetable');
  }
  return response.json();
}

export async function fetchBatchElectives(batchId) {
  const normId = normalizeBatchId(batchId);
  const baseUrl = await getApiBaseUrl();
  const response = await fetch(`${baseUrl}/batch/${encodeURIComponent(normId)}/electives`);
  if (!response.ok) {
    const errData = await response.json().catch(() => ({}));
    throw new Error(errData.detail || 'Failed to fetch electives');
  }
  return response.json();
}

export async function fetchFreeSlots(items, includeFaculty = false) {
  const params = new URLSearchParams();
  for (const item of items) {
    if (!item) continue;
    const isObj = typeof item === 'object' && item !== null;
    const val = isObj ? item.id : item;
    const type = isObj ? item.type : 'auto';

    if (type === 'faculty') {
      params.append('faculty_codes', val.trim().toUpperCase());
    } else {
      params.append('batch_ids', normalizeBatchId(val));
    }
  }

  if (includeFaculty) {
    params.append('include_faculty', 'true');
  }

  const baseUrl = await getApiBaseUrl();
  const response = await fetch(`${baseUrl}/free-slots?${params.toString()}`);
  if (!response.ok) {
    const errData = await response.json().catch(() => ({}));
    throw new Error(errData.detail || 'Failed to fetch free slots');
  }
  return response.json();
}

export async function fetchFreeRooms(day, slot, date = null, block = null) {
  const baseUrl = await getApiBaseUrl();
  let url = `${baseUrl}/rooms/free?day=${encodeURIComponent(day)}&slot=${encodeURIComponent(slot)}`;
  if (date) {
    url += `&date=${encodeURIComponent(date)}`;
  }
  if (block) {
    url += `&block=${encodeURIComponent(block)}`;
  }
  const response = await fetch(url);
  if (!response.ok) throw new Error('Failed to fetch free rooms');
  return response.json();
}

export async function fetchFacultyList() {
  const baseUrl = await getApiBaseUrl();
  const response = await fetch(`${baseUrl}/faculty`);
  if (!response.ok) throw new Error('Failed to fetch faculty list');
  return response.json();
}

export async function fetchFacultyClasses(facultyCode) {
  const baseUrl = await getApiBaseUrl();
  const response = await fetch(`${baseUrl}/faculty/${encodeURIComponent(facultyCode.trim())}`);
  if (!response.ok) throw new Error('Failed to fetch faculty classes');
  return response.json();
}

export async function addFacultyClass(classData) {
  const baseUrl = await getApiBaseUrl();
  const response = await fetch(`${baseUrl}/faculty/class`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(classData),
  });
  const data = await response.json();
  if (!response.ok) {
    throw new Error(data.detail || 'Failed to add class');
  }
  return data;
}

export async function deleteFacultyClass(timetableId) {
  const baseUrl = await getApiBaseUrl();
  const response = await fetch(`${baseUrl}/faculty/class/${timetableId}`, {
    method: 'DELETE',
  });
  const data = await response.json();
  if (!response.ok) {
    throw new Error(data.detail || 'Failed to delete class');
  }
  return data;
}

export async function fetchRoomSchedule(classroomId) {
  const baseUrl = await getApiBaseUrl();
  const response = await fetch(`${baseUrl}/room/${encodeURIComponent(classroomId.trim())}/schedule`);
  if (!response.ok) throw new Error('Failed to fetch room schedule');
  return response.json();
}

export async function createBooking(bookingData) {
  const baseUrl = await getApiBaseUrl();
  const response = await fetch(`${baseUrl}/booking`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(bookingData),
  });
  
  const data = await response.json();
  if (!response.ok) {
    throw new Error(data.detail || 'Booking failed');
  }
  return data;
}
