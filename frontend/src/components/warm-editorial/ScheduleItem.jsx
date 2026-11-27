import React from 'react';
import { Clock, MapPin, Users, BookOpen } from 'lucide-react';
import Badge from './Badge';

/**
 * ScheduleItem Component
 * Single timetable / seminar slot with editorial tactile structure.
 */
export const ScheduleItem = ({
  time = '09:00 - 10:30 AM',
  subject = 'Comparative Literature & Modernity',
  room = 'Hall 201',
  instructor = 'Dr. Julian Sterling',
  batch = 'Batch A (Year 3)',
  status = 'active', // 'active' | 'upcoming' | 'completed' | 'alert' | 'cancelled'
  type = 'Lecture', // 'Lecture' | 'Studio Lab' | 'Seminar' | 'Elective'
  className = '',
}) => {
  const statusConfig = {
    active: { label: 'In Session', variant: 'terracotta' },
    upcoming: { label: 'Next Up', variant: 'warning' },
    completed: { label: 'Concluded', variant: 'stone' },
    alert: { label: 'Room Changed', variant: 'alert' },
    cancelled: { label: 'Postponed', variant: 'alert' },
  };

  const statusInfo = statusConfig[status] || statusConfig.upcoming;

  return (
    <div
      className={`group relative flex flex-col sm:flex-row sm:items-center justify-between p-4 sm:p-5 rounded-xl bg-white dark:bg-[#1E1B18] border border-[#EAE5DE] dark:border-[#2E2A25] shadow-[0_4px_20px_rgba(0,0,0,0.03)] hover:border-[#C2410C]/40 hover:shadow-[0_6px_24px_rgba(0,0,0,0.04)] transition-all gap-4 ${className}`}
    >
      {/* Time & Type Stamp Column */}
      <div className="flex sm:flex-col items-center sm:items-start justify-between sm:justify-center sm:min-w-[130px] border-b sm:border-b-0 sm:border-r border-[#EAE5DE]/80 dark:border-[#2E2A25] pb-3 sm:pb-0 sm:pr-4">
        <span className="font-serif text-lg font-medium tracking-tight text-[#1C1917] dark:text-[#F5F5F4]">
          {time}
        </span>
        <span className="font-sans text-xs text-[#78716C] dark:text-[#A8A29E] flex items-center gap-1 mt-0.5">
          <Clock className="w-3 h-3 text-[#C2410C]" />
          {type}
        </span>
      </div>

      {/* Main Details */}
      <div className="flex-1 space-y-1.5 min-w-0">
        <div className="flex items-center gap-2 flex-wrap">
          <Badge variant={statusInfo.variant} size="sm">
            {statusInfo.label}
          </Badge>
          <span className="font-sans text-xs text-[#78716C] dark:text-[#A8A29E] flex items-center gap-1">
            <Users className="w-3 h-3" />
            {batch}
          </span>
        </div>

        <h4 className="font-serif text-lg font-medium tracking-tight text-[#1C1917] dark:text-[#F5F5F4] group-hover:text-[#C2410C] transition-colors truncate">
          {subject}
        </h4>

        <div className="flex items-center gap-4 text-xs font-sans text-[#78716C] dark:text-[#A8A29E] flex-wrap">
          <span className="flex items-center gap-1">
            <span className="w-1.5 h-1.5 rounded-full bg-[#0D5C46]" />
            {instructor}
          </span>
          <span className="flex items-center gap-1">
            <MapPin className="w-3.5 h-3.5 text-[#C2410C]" />
            <strong className="font-medium text-[#1C1917] dark:text-[#F5F5F4]">
              {room}
            </strong>
          </span>
        </div>
      </div>

      {/* Action / State pill */}
      <div className="sm:self-center shrink-0">
        <button
          type="button"
          className="w-full sm:w-auto px-3.5 py-1.5 text-xs font-sans font-medium rounded-lg bg-[#FAF8F5] dark:bg-[#2E2A25] text-[#1C1917] dark:text-[#F5F5F4] border border-[#EAE5DE] dark:border-[#2E2A25] hover:border-[#C2410C] hover:text-[#C2410C] active:scale-[0.98] transition-all focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#C2410C]/20"
        >
          View Session
        </button>
      </div>
    </div>
  );
};

export default ScheduleItem;
