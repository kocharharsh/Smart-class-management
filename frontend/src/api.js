const API_BASE_URL = 'http://localhost:8000';

export async function fetchTimetable(batchId) {
  const response = await fetch(`${API_BASE_URL}/timetable/${batchId}`);
  if (!response.ok) throw new Error('Failed to fetch timetable');
  return response.json();
}

export async function fetchFreeSlots(batchIds) {
  const queryParams = batchIds.map(id => `batch_ids=${encodeURIComponent(id)}`).join('&');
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
