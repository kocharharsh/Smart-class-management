import React from 'react';

/**
 * StudentAvatarStack Component
 * Multi-layered cohort avatar stack with tactile borders and warm paper backing.
 */
export const StudentAvatarStack = ({
  students = [],
  max = 4,
  size = 'md',
  className = '',
}) => {
  const visible = students.slice(0, max);
  const remaining = Math.max(0, students.length - max);

  const sizeClasses = {
    sm: 'w-7 h-7 text-[10px]',
    md: 'w-8 h-8 text-xs',
    lg: 'w-10 h-10 text-sm',
  };

  const ringClasses = 'ring-2 ring-white dark:ring-[#1E1B18] shadow-xs';

  // Warm tactile palette for avatar fallbacks
  const fallbackBgs = [
    'bg-[#EAE5DE] text-[#78716C]',
    'bg-[#FED7AA] text-[#C2410C]',
    'bg-[#D1FAE5] text-[#0D5C46]',
    'bg-[#FEF08A] text-[#B45309]',
    'bg-[#E7E5E4] text-[#1C1917]',
  ];

  return (
    <div className={`flex items-center -space-x-2 overflow-hidden py-0.5 ${className}`}>
      {visible.map((student, idx) => {
        const name = typeof student === 'string' ? student : student.name || 'Student';
        const image = typeof student === 'object' ? student.avatar : null;
        const initials = name
          .split(' ')
          .map((n) => n[0])
          .slice(0, 2)
          .join('')
          .toUpperCase();
        const bg = fallbackBgs[idx % fallbackBgs.length];

        return (
          <div
            key={idx}
            title={name}
            className={`relative inline-flex items-center justify-center rounded-full font-sans font-medium select-none transition-transform hover:z-10 hover:scale-105 ${sizeClasses[size]} ${ringClasses} ${
              image ? 'bg-stone-100' : bg
            }`}
          >
            {image ? (
              <img
                src={image}
                alt={name}
                className="w-full h-full rounded-full object-cover"
              />
            ) : (
              <span>{initials}</span>
            )}
          </div>
        );
      })}

      {remaining > 0 && (
        <div
          title={`${remaining} more students`}
          className={`relative inline-flex items-center justify-center rounded-full font-sans font-semibold bg-[#FAF8F5] dark:bg-[#2E2A25] text-[#78716C] dark:text-[#A8A29E] border border-[#EAE5DE] dark:border-[#2E2A25] ${sizeClasses[size]} ${ringClasses}`}
        >
          +{remaining}
        </div>
      )}
    </div>
  );
};

export default StudentAvatarStack;
