import React from 'react';
import { BookOpen, Calendar, Clock, MapPin, ArrowUpRight, CheckCircle2 } from 'lucide-react';
import Badge from './Badge';
import StudentAvatarStack from './StudentAvatarStack';

/**
 * SyllabusCard Component
 * Editorial course syllabus/seminar overview card.
 * Warm paper aesthetics, serif headers, tactile metadata chips, and cohort avatar stack.
 */
export const SyllabusCard = ({
  code = 'DES-310',
  title = 'Typography & Editorial Architecture',
  department = 'Visual & Liberal Arts',
  instructor = 'Prof. Elena Rostova',
  time = 'Mon, Wed 10:00 – 11:30 AM',
  room = 'Studio Hall 4B',
  progress = 68,
  status = 'active', // 'active' | 'completed' | 'upcoming'
  students = ['Amara Vance', 'Julian Thorne', 'Maya Lin', 'Kiran Patel', 'Chloe Zhao'],
  onViewSyllabus,
  className = '',
}) => {
  const statusBadges = {
    active: { label: 'In Progress', variant: 'terracotta' },
    completed: { label: 'Completed', variant: 'success' },
    upcoming: { label: 'Upcoming Term', variant: 'stone' },
  };

  const currentBadge = statusBadges[status] || statusBadges.active;

  return (
    <article
      className={`group relative flex flex-col justify-between rounded-2xl bg-white dark:bg-[#1E1B18] border border-[#EAE5DE] dark:border-[#2E2A25] shadow-[0_4px_20px_rgba(0,0,0,0.03)] p-6 space-y-6 transition-all duration-300 hover:border-[#C2410C]/40 hover:shadow-[0_8px_30px_rgba(194,65,12,0.06)] ${className}`}
    >
      {/* Top Meta Bar */}
      <div className="flex items-start justify-between gap-4">
        <div className="space-y-1">
          <div className="flex items-center gap-2 flex-wrap">
            <span className="font-sans text-xs font-semibold tracking-wider uppercase text-[#C2410C]">
              {code}
            </span>
            <span className="text-[#EAE5DE] dark:text-[#2E2A25]">•</span>
            <span className="font-sans text-xs text-[#78716C] dark:text-[#A8A29E]">
              {department}
            </span>
          </div>
          <h3 className="font-serif text-xl sm:text-2xl font-medium tracking-tight text-[#1C1917] dark:text-[#F5F5F4] group-hover:text-[#C2410C] transition-colors leading-snug">
            {title}
          </h3>
        </div>
        <Badge variant={currentBadge.variant}>{currentBadge.label}</Badge>
      </div>

      {/* Instructor & Schedule Grid */}
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 pt-1 border-t border-[#EAE5DE]/60 dark:border-[#2E2A25]">
        <div className="flex items-center gap-2 text-xs font-sans text-[#78716C] dark:text-[#A8A29E]">
          <Clock className="w-3.5 h-3.5 text-[#C2410C] shrink-0" />
          <span className="truncate">{time}</span>
        </div>
        <div className="flex items-center gap-2 text-xs font-sans text-[#78716C] dark:text-[#A8A29E]">
          <MapPin className="w-3.5 h-3.5 text-[#0D5C46] shrink-0" />
          <span className="truncate">{room}</span>
        </div>
      </div>

      {/* Cohort & Progress Footer */}
      <div className="space-y-3 pt-4 border-t border-[#EAE5DE]/60 dark:border-[#2E2A25]">
        <div className="flex items-center justify-between text-xs">
          <span className="font-sans text-[#78716C] dark:text-[#A8A29E]">
            Cohort Syllabus Completion
          </span>
          <span className="font-sans font-medium text-[#1C1917] dark:text-[#F5F5F4]">
            {progress}%
          </span>
        </div>

        {/* Tactile Organic Progress Bar */}
        <div className="h-2 w-full bg-[#FAF8F5] dark:bg-[#2E2A25] rounded-full overflow-hidden p-0.5 border border-[#EAE5DE]/80 dark:border-[#2E2A25]">
          <div
            className="h-full bg-gradient-to-r from-[#C2410C] to-[#EA580C] rounded-full transition-all duration-500"
            style={{ width: `${progress}%` }}
          />
        </div>

        <div className="flex items-center justify-between pt-2">
          {/* Avatar stack */}
          <div className="flex items-center gap-2">
            <StudentAvatarStack students={students} max={3} size="sm" />
            <span className="font-sans text-xs text-[#78716C] dark:text-[#A8A29E]">
              {students.length} students
            </span>
          </div>

          {/* Action button */}
          <button
            type="button"
            onClick={onViewSyllabus}
            className="inline-flex items-center gap-1 text-xs font-sans font-medium text-[#C2410C] hover:text-[#9A3412] hover:underline transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#C2410C]/20 rounded"
          >
            Syllabus Doc
            <ArrowUpRight className="w-3.5 h-3.5" />
          </button>
        </div>
      </div>
    </article>
  );
};

export default SyllabusCard;
