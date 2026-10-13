const API_BASE_URL = 'http://localhost:8000';

export function normalizeBatchId(batchId) {
  if (!batchId) return '';
  const trimmed = batchId.trim().toUpperCase();
  // If length >= 4 and the last character is a digit (1 -> A, 2 -> B, etc.)
  // Valid ONLY for subsection part
  if (trimmed.length >= 4 && /[1-9]/.test(trimmed.slice(-1))) {
    const digit = parseInt(trimmed.slice(-1), 10);
    const subSecChar = String.fromCharCode('A'.charCodeAt(0) + digit - 1);
    return trimmed.slice(0, -1) + subSecChar;
  }
  return trimmed;
}

export async function fetchTimetable(batchId, electives = []) {
  const normId = normalizeBatchId(batchId);
  let url = `${API_BASE_URL}/timetable/${encodeURIComponent(normId)}`;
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
  const response = await fetch(`${API_BASE_URL}/batch/${encodeURIComponent(normId)}/electives`);
  if (!response.ok) {
    const errData = await response.json().catch(() => ({}));
    throw new Error(errData.detail || 'Failed to fetch electives');
  }
  return response.json();
}

export async function fetchFreeSlots(batchIds) {
  const normalized = batchIds.map(id => normalizeBatchId(id));
  const queryParams = normalized.map(id => `batch_ids=${encodeURIComponent(id)}`).join('&');
  const response = await fetch(`${API_BASE_URL}/free-slots?${queryParams}`);
  if (!response.ok) throw new Error('Failed to fetch free slots');
  return response.json();
}

export async function fetchFreeRooms(day, slot) {
  const response = await fetch(`${API_BASE_URL}/rooms/free?day=${day}&slot=${slot}`);
  if (!response.ok) throw new Error('Failed to fetch free rooms');
  return response.json();
}

export async function fetchFacultyClasses(facultyCode) {
  const response = await fetch(`${API_BASE_URL}/faculty/${facultyCode}`);
  if (!response.ok) throw new Error('Failed to fetch faculty classes');
  return response.json();
}

export async function createBooking(bookingData) {
  const response = await fetch(`${API_BASE_URL}/booking`, {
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
