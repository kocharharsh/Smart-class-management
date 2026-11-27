import React from 'react';

/**
 * Warm Editorial Badge Component
 * Complies with Warm Editorial tokens:
 * - Rounded-full pill shape
 * - Muted tactile borders & organic tinted backgrounds
 */
export const Badge = ({
  children,
  variant = 'default',
  size = 'md',
  className = '',
  icon: Icon = null,
}) => {
  const variantStyles = {
    // Primary Terracotta
    default: 'bg-[#C2410C]/10 text-[#C2410C] border border-[#C2410C]/20 dark:bg-[#C2410C]/20 dark:text-[#FB923C]',
    terracotta: 'bg-[#C2410C]/10 text-[#C2410C] border border-[#C2410C]/20 dark:bg-[#C2410C]/20 dark:text-[#FB923C]',
    
    // Warm Forest Pine
    forest: 'bg-[#0D5C46]/10 text-[#0D5C46] border border-[#0D5C46]/20 dark:bg-[#0D5C46]/25 dark:text-[#34D399]',
    
    // Stone / Warm Sand
    stone: 'bg-[#EAE5DE]/60 text-[#78716C] border border-[#EAE5DE] dark:bg-[#2E2A25] dark:text-[#A8A29E] dark:border-[#2E2A25]',
    
    // Status: Complete / Success
    success: 'bg-emerald-50 text-[#15803D] border border-emerald-200/60 dark:bg-emerald-950/40 dark:text-emerald-400 dark:border-emerald-800/40',
    
    // Status: Warning / Important
    warning: 'bg-[#FEF3C7] text-[#B45309] border border-amber-200/70 dark:bg-amber-950/40 dark:text-amber-300 dark:border-amber-800/40',
    
    // Status: Late / Alert
    alert: 'bg-red-50 text-[#B91C1C] border border-red-200/60 dark:bg-red-950/40 dark:text-red-400 dark:border-red-800/40',
  };

  const sizeStyles = {
    sm: 'px-2 py-0.5 text-[11px]',
    md: 'px-2.5 py-0.5 text-xs',
    lg: 'px-3 py-1 text-sm',
  };

  return (
    <span
      className={`inline-flex items-center gap-1.5 font-sans font-medium rounded-full transition-colors ${
        variantStyles[variant] || variantStyles.default
      } ${sizeStyles[size] || sizeStyles.md} ${className}`}
    >
      {Icon && <Icon className="w-3 h-3 shrink-0" />}
      {children}
    </span>
  );
};

export default Badge;
