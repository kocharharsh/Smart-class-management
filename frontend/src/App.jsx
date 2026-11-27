import React, { useState } from 'react';
import { BrowserRouter as Router, Routes, Route, NavLink, useLocation } from 'react-router-dom';
import { 
  Calendar, 
  Clock, 
  DoorOpen, 
  GraduationCap, 
  Menu, 
  X, 
  PanelLeftClose, 
  PanelLeftOpen,
  Sparkles,
  Layers
} from 'lucide-react';
import Timetable from './pages/Timetable';
import FreeSlots from './pages/FreeSlots';
import Rooms from './pages/Rooms';
import FacultyTimetable from './pages/FacultyTimetable';

const NAV_ITEMS = [
  {
    name: 'Timetable',
    path: '/',
    icon: Calendar,
    description: 'Weekly class schedule & electives',
  },
  {
    name: 'Faculty Timetable',
    path: '/faculty',
    icon: GraduationCap,
    description: 'Personal teaching schedule lookup',
  },
  {
    name: 'Free Slot Finder',
    path: '/free-slots',
    icon: Clock,
    description: 'Find open study & lecture windows',
  },
  {
    name: 'Find & Book Rooms',
    path: '/rooms',
    icon: DoorOpen,
    description: 'Classrooms & hall reservations',
  },
];

function AppContent() {
  const [isSidebarHovered, setIsSidebarHovered] = useState(false);
  const [isMobileOpen, setIsMobileOpen] = useState(false);
  const location = useLocation();

  const currentNav = NAV_ITEMS.find(item => item.path === location.pathname) || NAV_ITEMS[0];

  return (
    <div className="h-screen w-screen overflow-hidden overflow-x-hidden bg-[#FAF8F5] dark:bg-[#141210] flex font-sans text-[#1C1917] dark:text-[#F5F5F4] selection:bg-[#C2410C] selection:text-white dark:selection:bg-[#C2410C] dark:selection:text-white">
      {/* Mobile Drawer Backdrop */}
      {isMobileOpen && (
        <div 
          onClick={() => setIsMobileOpen(false)}
          className="fixed inset-0 z-40 bg-black/50 backdrop-blur-xs lg:hidden transition-opacity"
        />
      )}

      {/* Dock spacer for desktop so content never jumps when sidebar expands on hover */}
      <div className="hidden lg:block w-16 shrink-0 h-screen pointer-events-none" />

      {/* Dynamic Sidebar Menu: expands on mouse hover, collapses when mouse leaves */}
      <aside
        onMouseEnter={() => setIsSidebarHovered(true)}
        onMouseLeave={() => setIsSidebarHovered(false)}
        className={`fixed top-0 left-0 h-screen z-50 flex flex-col justify-between bg-white dark:bg-[#1E1B18] border-r border-[#EAE5DE] dark:border-[#2E2A25] transition-all duration-300 ease-in-out shrink-0 select-none ${
          isMobileOpen 
            ? 'translate-x-0 w-72 shadow-2xl' 
            : '-translate-x-full lg:translate-x-0'
        } ${isSidebarHovered || isMobileOpen ? 'w-64 shadow-2xl' : 'w-16 shadow-none'}`}
      >
        {/* Brand Header */}
        <div>
          <div className="h-14 px-3.5 flex items-center justify-between border-b border-[#EAE5DE] dark:border-[#2E2A25]">
            <div className="flex items-center gap-3 overflow-hidden">
              <div className="w-9 h-9 rounded-xl bg-[#C2410C] text-white flex items-center justify-center shrink-0 shadow-[0_2px_8px_rgba(194,65,12,0.25)]">
                <GraduationCap className="w-5 h-5" />
              </div>
              {(isSidebarHovered || isMobileOpen) && (
                <div className="leading-tight truncate">
                  <span className="font-serif text-lg font-medium tracking-tight text-[#1C1917] dark:text-[#F5F5F4] block truncate">
                    SmartClass
                  </span>
                </div>
              )}
            </div>

            {/* Mobile Close Button */}
            <button
              onClick={() => setIsMobileOpen(false)}
              className="lg:hidden p-1.5 rounded-lg text-[#78716C] hover:text-[#1C1917] dark:hover:text-[#F5F5F4]"
            >
              <X className="w-5 h-5" />
            </button>
          </div>

          {/* Navigation Links */}
          <div className="p-2 space-y-1">
            <div className={`px-2 py-1 text-[10px] font-sans font-semibold uppercase tracking-wider text-[#78716C] dark:text-[#A8A29E] ${!isSidebarHovered && !isMobileOpen ? 'hidden' : 'block'}`}>
              Navigation
            </div>

            {NAV_ITEMS.map((item) => {
              const Icon = item.icon;
              return (
                <NavLink
                  key={item.path}
                  to={item.path}
                  onClick={() => setIsMobileOpen(false)}
                  title={!isSidebarHovered ? item.name : undefined}
                  className={({ isActive }) =>
                    `group relative flex items-center gap-3 px-3 py-2.5 rounded-xl text-sm font-sans font-medium transition-all ${
                      isActive
                        ? 'bg-[#FAF8F5] dark:bg-[#25221F] text-[#C2410C] border border-[#EAE5DE] dark:border-[#2E2A25] shadow-xs'
                        : 'text-[#78716C] dark:text-[#A8A29E] hover:text-[#1C1917] dark:hover:text-[#F5F5F4] hover:bg-[#FAF8F5] dark:hover:bg-[#25221F]'
                    } ${!isSidebarHovered && !isMobileOpen ? 'justify-center px-0' : ''}`
                  }
                >
                  {({ isActive }) => (
                    <>
                      <Icon
                        className={`w-5 h-5 shrink-0 transition-colors ${
                          isActive
                            ? 'text-[#C2410C]'
                            : 'text-[#78716C] dark:text-[#A8A29E] group-hover:text-[#1C1917] dark:group-hover:text-[#F5F5F4]'
                        }`}
                      />
                      {(isSidebarHovered || isMobileOpen) && (
                        <div className="flex-1 min-w-0">
                          <div className="flex items-center justify-between">
                            <span className="truncate">{item.name}</span>
                          </div>
                          <p className="text-[11px] text-[#78716C]/70 dark:text-[#A8A29E]/60 truncate font-normal">
                            {item.description}
                          </p>
                        </div>
                      )}
                    </>
                  )}
                </NavLink>
              );
            })}
          </div>
        </div>
      </aside>

      {/* Main Content Area */}
      <div className="flex-1 min-w-0 flex flex-col h-screen overflow-hidden">
        {/* Top Navbar */}
        <header className="h-10 px-3 bg-white dark:bg-[#1E1B18] border-b border-[#EAE5DE] dark:border-[#2E2A25] shrink-0 flex items-center justify-between shadow-[0_1px_6px_rgba(0,0,0,0.02)]">
          <div className="flex items-center gap-3">
            {/* Mobile Hamburger Button */}
            <button
              onClick={() => setIsMobileOpen(true)}
              className="lg:hidden p-1.5 rounded-lg text-[#78716C] hover:text-[#1C1917] dark:hover:text-[#F5F5F4] hover:bg-[#FAF8F5] dark:hover:bg-[#2E2A25] transition-colors cursor-pointer"
              title="Open Navigation"
            >
              <Menu className="w-5 h-5" />
            </button>

            {/* Current Section Breadcrumb */}
            <div className="flex items-center gap-2 text-sm font-sans">
              <span className="font-serif font-medium text-sm sm:text-base text-[#1C1917] dark:text-[#F5F5F4]">
                {currentNav.name}
              </span>
              <span className="text-[#EAE5DE] dark:text-[#2E2A25] hidden sm:inline">•</span>
              <span className="text-xs text-[#78716C] dark:text-[#A8A29E] hidden sm:inline">
                {currentNav.description}
              </span>
            </div>
          </div>
        </header>

        {/* Workspace Canvas (Full screen height, no scrolling on parent) */}
        <main className="flex-1 min-h-0 w-full overflow-hidden p-1 sm:p-1.5">
          <Routes>
            <Route path="/" element={<Timetable />} />
            <Route path="/faculty" element={<FacultyTimetable />} />
            <Route path="/free-slots" element={<FreeSlots />} />
            <Route path="/rooms" element={<Rooms />} />
          </Routes>
        </main>
      </div>
    </div>
  );
}

function App() {
  return (
    <Router>
      <AppContent />
    </Router>
  );
}

export default App;
