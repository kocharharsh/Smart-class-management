import React from 'react';
import { NavLink } from 'react-router-dom';
import { 
  Calendar, 
  Clock, 
  DoorOpen, 
  BookOpen, 
  Sparkles, 
  Compass, 
  Layers,
  GraduationCap
} from 'lucide-react';
import StudentAvatarStack from './StudentAvatarStack';

/**
 * Sidebar Component
 * Tactile navigation for the liberal arts studio / smart class management application.
 */
export const Sidebar = ({
  cohortName = 'Studio Cohort 2026',
  term = 'Autumn Trimester',
  className = '',
}) => {
  const navigationItems = [
    { name: 'Studio Timetable', path: '/', icon: Calendar },
    { name: 'Free Studio Slots', path: '/free-slots', icon: Clock },
    { name: 'Find & Book Rooms', path: '/rooms', icon: DoorOpen },
  ];

  return (
    <aside
      className={`w-64 shrink-0 flex flex-col justify-between h-screen sticky top-0 bg-white dark:bg-[#1E1B18] border-r border-[#EAE5DE] dark:border-[#2E2A25] p-5 select-none ${className}`}
    >
      {/* Top Branding Section */}
      <div className="space-y-6">
        <div className="flex items-center gap-3 px-2">
          <div className="w-10 h-10 rounded-xl bg-[#C2410C] text-white flex items-center justify-center shadow-[0_2px_8px_rgba(194,65,12,0.25)]">
            <GraduationCap className="w-5 h-5" />
          </div>
          <div>
            <h2 className="font-serif text-xl font-medium tracking-tight text-[#1C1917] dark:text-[#F5F5F4] leading-tight">
              SmartClass
            </h2>
            <p className="font-sans text-[11px] uppercase tracking-wider text-[#78716C] dark:text-[#A8A29E] font-medium">
              Editorial Studio
            </p>
          </div>
        </div>

        {/* Current Term Ribbon */}
        <div className="px-3.5 py-2.5 rounded-xl bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE] dark:border-[#2E2A25] space-y-1">
          <div className="flex items-center justify-between text-[11px] font-sans">
            <span className="text-[#78716C] dark:text-[#A8A29E]">Active Session</span>
            <span className="w-2 h-2 rounded-full bg-[#0D5C46]" title="Session Live" />
          </div>
          <div className="font-serif text-sm font-medium text-[#1C1917] dark:text-[#F5F5F4] truncate">
            {term}
          </div>
        </div>

        {/* Navigation Section */}
        <div className="space-y-1">
          <p className="px-3 text-[10px] uppercase font-sans font-semibold tracking-wider text-[#78716C] dark:text-[#A8A29E] mb-2">
            Workspace
          </p>
          <nav className="space-y-1">
            {navigationItems.map((item) => {
              const Icon = item.icon;
              return (
                <NavLink
                  key={item.path}
                  to={item.path}
                  className={({ isActive }) =>
                    `flex items-center gap-3 px-3 py-2.5 rounded-lg text-sm font-sans font-medium transition-all ${
                      isActive
                        ? 'bg-[#FAF8F5] dark:bg-[#25221F] text-[#C2410C] border border-[#EAE5DE] dark:border-[#2E2A25] shadow-xs'
                        : 'text-[#78716C] dark:text-[#A8A29E] hover:text-[#1C1917] dark:hover:text-[#F5F5F4] hover:bg-[#FAF8F5] dark:hover:bg-[#25221F]'
                    }`
                  }
                >
                  {({ isActive }) => (
                    <>
                      <Icon
                        className={`w-4 h-4 shrink-0 transition-colors ${
                          isActive
                            ? 'text-[#C2410C]'
                            : 'text-[#78716C] dark:text-[#A8A29E]'
                        }`}
                      />
                      <span>{item.name}</span>
                    </>
                  )}
                </NavLink>
              );
            })}
          </nav>
        </div>
      </div>

      {/* Bottom Cohort Card */}
      <div className="pt-4 border-t border-[#EAE5DE] dark:border-[#2E2A25] space-y-3">
        <div className="flex items-center justify-between px-1">
          <div className="space-y-0.5">
            <span className="font-sans text-[11px] text-[#78716C] dark:text-[#A8A29E]">
              Joined Cohort
            </span>
            <div className="font-serif text-sm font-medium text-[#1C1917] dark:text-[#F5F5F4]">
              {cohortName}
            </div>
          </div>
        </div>

        <div className="flex items-center justify-between px-1">
          <StudentAvatarStack
            students={['Maya Lin', 'Julian', 'Amara', 'Kai', 'Sofia']}
            max={3}
            size="sm"
          />
          <span className="font-sans text-[11px] font-medium text-[#0D5C46] dark:text-[#34D399] bg-[#0D5C46]/10 px-2 py-0.5 rounded-full">
            Online
          </span>
        </div>
      </div>
    </aside>
  );
};

export default Sidebar;
