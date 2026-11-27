import React from 'react';

/**
 * Warm Editorial Button Component
 * - Tactile feel with active:scale-[0.98]
 * - Terracotta focus rings
 * - Warm typography and clean elevation
 */
export const Button = React.forwardRef(({
  children,
  variant = 'primary',
  size = 'md',
  className = '',
  disabled = false,
  icon: Icon = null,
  iconPosition = 'left',
  ...props
}, ref) => {
  const baseStyles =
    'inline-flex items-center justify-center font-sans font-medium rounded-lg transition-all active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#C2410C]/20 focus-visible:border-[#C2410C] disabled:opacity-50 disabled:pointer-events-none disabled:active:scale-100 cursor-pointer select-none';

  const variantStyles = {
    // Primary Terracotta
    primary:
      'bg-[#C2410C] text-white hover:bg-[#9A3412] shadow-[0_2px_8px_rgba(194,65,12,0.18)] border border-transparent',
    
    // Warm Forest Pine
    forest:
      'bg-[#0D5C46] text-white hover:bg-[#094333] shadow-[0_2px_8px_rgba(13,92,70,0.18)] border border-transparent',
    
    // Tactile Outline / Paper Surface
    outline:
      'bg-white dark:bg-[#1E1B18] border border-[#EAE5DE] dark:border-[#2E2A25] text-[#1C1917] dark:text-[#F5F5F4] hover:bg-[#FAF8F5] dark:hover:bg-[#2E2A25] hover:border-[#C2410C] shadow-[0_2px_6px_rgba(0,0,0,0.02)]',
    
    // Muted Ghost
    ghost:
      'text-[#78716C] dark:text-[#A8A29E] hover:text-[#1C1917] dark:hover:text-[#F5F5F4] hover:bg-[#FAF8F5] dark:hover:bg-[#2E2A25]',
    
    // Soft Terracotta Tint
    soft:
      'bg-[#C2410C]/10 text-[#C2410C] hover:bg-[#C2410C]/20 dark:bg-[#C2410C]/20 dark:text-[#FB923C] border border-[#C2410C]/20',
  };

  const sizeStyles = {
    sm: 'h-8 px-3 text-xs gap-1.5',
    md: 'h-10 px-4 text-sm gap-2',
    lg: 'h-11 px-5 text-base gap-2.5',
    icon: 'h-10 w-10 p-0',
  };

  return (
    <button
      ref={ref}
      disabled={disabled}
      className={`${baseStyles} ${variantStyles[variant] || variantStyles.primary} ${
        sizeStyles[size] || sizeStyles.md
      } ${className}`}
      {...props}
    >
      {Icon && iconPosition === 'left' && <Icon className="w-4 h-4 shrink-0" />}
      {children}
      {Icon && iconPosition === 'right' && <Icon className="w-4 h-4 shrink-0" />}
    </button>
  );
});

Button.displayName = 'Button';
export default Button;
