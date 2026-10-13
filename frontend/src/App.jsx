import React from 'react';
import { BrowserRouter as Router, Routes, Route, Link } from 'react-router-dom';
import { Calendar, Clock, DoorOpen, PlusCircle } from 'lucide-react';
import Timetable from './pages/Timetable';
import FreeSlots from './pages/FreeSlots';
import Rooms from './pages/Rooms';

function App() {
  return (
    <Router>
      <div className="min-h-screen bg-gray-50 flex flex-col font-sans">
        {/* Navbar */}
        <nav className="bg-white shadow-sm border-b border-gray-100 sticky top-0 z-50">
          <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
            <div className="flex justify-between h-16">
              <div className="flex">
                <div className="flex-shrink-0 flex items-center">
                  <span className="text-xl font-bold bg-gradient-to-r from-blue-600 to-indigo-600 bg-clip-text text-transparent">
                    SmartClass
                  </span>
                </div>
                <div className="hidden sm:ml-8 sm:flex sm:space-x-8">
                  <Link to="/" className="text-gray-700 hover:text-blue-600 inline-flex items-center px-1 pt-1 border-b-2 border-transparent hover:border-blue-600 text-sm font-medium transition-colors duration-200">
                    <Calendar className="w-4 h-4 mr-2" />
                    Timetable
                  </Link>
                  <Link to="/free-slots" className="text-gray-700 hover:text-blue-600 inline-flex items-center px-1 pt-1 border-b-2 border-transparent hover:border-blue-600 text-sm font-medium transition-colors duration-200">
                    <Clock className="w-4 h-4 mr-2" />
                    Free Slots
                  </Link>
                  <Link to="/rooms" className="text-gray-700 hover:text-blue-600 inline-flex items-center px-1 pt-1 border-b-2 border-transparent hover:border-blue-600 text-sm font-medium transition-colors duration-200">
                    <DoorOpen className="w-4 h-4 mr-2" />
                    Find & Book Rooms
                  </Link>
                </div>
              </div>
            </div>
          </div>
        </nav>

        {/* Main Content */}
        <main className="flex-grow max-w-7xl w-full mx-auto px-4 sm:px-6 lg:px-8 py-8">
          <Routes>
            <Route path="/" element={<Timetable />} />
            <Route path="/free-slots" element={<FreeSlots />} />
            <Route path="/rooms" element={<Rooms />} />
          </Routes>
        </main>
        
        {/* Footer */}
        <footer className="bg-white border-t border-gray-200 mt-auto">
          <div className="max-w-7xl mx-auto py-6 px-4 sm:px-6 lg:px-8">
            <p className="text-center text-sm text-gray-500">
              Smart Class Display & Room Booking System
            </p>
          </div>
        </footer>
      </div>
    </Router>
  );
}

export default App;
