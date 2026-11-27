import React from 'react';
import { ArrowUpRight, ArrowDownRight, Minus } from 'lucide-react';

/**
 * StatCard Component
 * Editorial metric display with serif numerals and tactile borders.
 */
export const StatCard = ({
  label = 'Weekly Lectures',
  value = '24',
  unit = 'hrs',
  change = '+12%',
  trend = 'up', // 'up' | 'down' | 'neutral'
  caption = 'vs. previous trimester',
  icon: Icon = null,
  className = '',
}) => {
  return (
    <div
      className={`rounded-2xl bg-white dark:bg-[#1E1B18] border border-[#EAE5DE] dark:border-[#2E2A25] shadow-[0_4px_20px_rgba(0,0,0,0.03)] p-6 space-y-3 transition-all hover:border-[#C2410C]/30 ${className}`}
    >
      <div className="flex items-center justify-between text-xs font-sans text-[#78716C] dark:text-[#A8A29E]">
        <span className="uppercase tracking-wider font-semibold text-[11px]">
          {label}
        </span>
        {Icon && (
          <div className="w-7 h-7 rounded-lg bg-[#FAF8F5] dark:bg-[#25221F] border border-[#EAE5DE] dark:border-[#2E2A25] flex items-center justify-center text-[#C2410C]">
            <Icon className="w-3.5 h-3.5" />
          </div>
        )}
      </div>

      <div className="flex items-baseline gap-2">
        <span className="font-serif text-3xl sm:text-4xl font-medium tracking-tight text-[#1C1917] dark:text-[#F5F5F4]">
          {value}
        </span>
        {unit && (
          <span className="font-sans text-sm font-medium text-[#78716C] dark:text-[#A8A29E]">
            {unit}
          </span>
        )}
      </div>

      {(change || caption) && (
        <div className="flex items-center gap-2 pt-1 border-t border-[#EAE5DE]/60 dark:border-[#2E2A25] text-xs font-sans">
          {change && (
            <span
              className={`inline-flex items-center font-medium ${
                trend === 'up'
                  ? 'text-[#15803D]'
                  : trend === 'down'
                  ? 'text-[#B91C1C]'
                  : 'text-[#78716C]'
              }`}
            >
              {trend === 'up' && <ArrowUpRight className="w-3.5 h-3.5 mr-0.5" />}
              {trend === 'down' && <ArrowDownRight className="w-3.5 h-3.5 mr-0.5" />}
              {trend === 'neutral' && <Minus className="w-3 h-3 mr-0.5" />}
              {change}
            </span>
          )}
          {caption && (
            <span className="text-[#78716C] dark:text-[#A8A29E] truncate">
              {caption}
            </span>
          )}
        </div>
      )}
    </div>
  );
};

export default StatCard;
