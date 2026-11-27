import React from 'react';
import { Bell, Pin, ArrowRight, AlertCircle, Info, Sparkles } from 'lucide-react';
import Badge from './Badge';

/**
 * AnnouncementWidget Component
 * Tactile bulletin board with warm paper cards, alert tints, and editorial typography.
 */
export const AnnouncementWidget = ({
  announcements = [
    {
      id: 1,
      pinned: true,
      priority: 'warning', // 'warning' | 'alert' | 'normal'
      title: 'Studio Room Reallocation for Midterm Critiques',
      author: 'Academic Dean Office',
      date: 'Today, 2:30 PM',
      snippet:
        'All Architectural Theory presentations originally scheduled in Hall 301 will move to the Main Studio Pavilion due to acoustics setup.',
      badge: 'Important Note',
    },
    {
      id: 2,
      pinned: false,
      priority: 'normal',
      title: 'Cohort Elective Selection Closes This Friday',
      author: 'Registrar & Student Affairs',
      date: 'Yesterday',
      snippet:
        'Please review your track buckets before midnight. Late enrollments require departmental chair manual authorization.',
      badge: 'Curriculum',
    },
  ],
  onViewAll,
  className = '',
}) => {
  return (
    <div
      className={`rounded-2xl bg-white dark:bg-[#1E1B18] border border-[#EAE5DE] dark:border-[#2E2A25] shadow-[0_4px_20px_rgba(0,0,0,0.03)] p-6 space-y-5 ${className}`}
    >
      {/* Widget Header */}
      <div className="flex items-center justify-between pb-3 border-b border-[#EAE5DE] dark:border-[#2E2A25]">
        <div className="flex items-center gap-2.5">
          <div className="w-8 h-8 rounded-lg bg-[#C2410C]/10 text-[#C2410C] flex items-center justify-center">
            <Bell className="w-4 h-4" />
          </div>
          <div>
            <h3 className="font-serif text-xl font-medium tracking-tight text-[#1C1917] dark:text-[#F5F5F4]">
              Studio Dispatches
            </h3>
            <p className="font-sans text-xs text-[#78716C] dark:text-[#A8A29E]">
              Notices, room shifts, & cohort announcements
            </p>
          </div>
        </div>
        {onViewAll && (
          <button
            onClick={onViewAll}
            className="text-xs font-sans font-medium text-[#C2410C] hover:text-[#9A3412] flex items-center gap-1 transition-colors"
          >
            Archive <ArrowRight className="w-3.5 h-3.5" />
          </button>
        )}
      </div>

      {/* Announcement List */}
      <div className="space-y-3.5">
        {announcements.map((item) => {
          const isWarning = item.priority === 'warning';
          const isAlert = item.priority === 'alert';

          // Card backgrounds complying with design tokens
          const cardBg = isWarning
            ? 'bg-[#FEF3C7] border-amber-300/80 dark:bg-amber-950/30 dark:border-amber-900/60'
            : isAlert
            ? 'bg-red-50 border-red-200 dark:bg-red-950/30 dark:border-red-900/60'
            : 'bg-[#FAF8F5] border-[#EAE5DE] dark:bg-[#25221F] dark:border-[#2E2A25]';

          return (
            <div
              key={item.id}
              className={`p-4 rounded-xl border transition-all ${cardBg} hover:shadow-[0_4px_12px_rgba(0,0,0,0.02)]`}
            >
              <div className="flex items-center justify-between gap-2 mb-2">
                <div className="flex items-center gap-2">
                  {item.pinned && (
                    <Pin className="w-3.5 h-3.5 text-[#C2410C] shrink-0 fill-current" />
                  )}
                  {item.badge && (
                    <Badge
                      variant={
                        isWarning ? 'warning' : isAlert ? 'alert' : 'stone'
                      }
                      size="sm"
                    >
                      {item.badge}
                    </Badge>
                  )}
                </div>
                <span className="font-sans text-[11px] text-[#78716C] dark:text-[#A8A29E]">
                  {item.date}
                </span>
              </div>

              <h4 className="font-serif text-base font-medium tracking-tight text-[#1C1917] dark:text-[#F5F5F4] mb-1">
                {item.title}
              </h4>

              <p className="font-sans text-xs text-[#78716C] dark:text-[#A8A29E] leading-relaxed mb-3">
                {item.snippet}
              </p>

              <div className="flex items-center justify-between text-[11px] font-sans text-[#78716C] dark:text-[#A8A29E] pt-2 border-t border-black/5 dark:border-white/5">
                <span>By {item.author}</span>
                <span className="text-[#C2410C] font-medium hover:underline cursor-pointer">
                  Read details
                </span>
              </div>
            </div>
          );
        })}
      </div>
    </div>
  );
};

export default AnnouncementWidget;
