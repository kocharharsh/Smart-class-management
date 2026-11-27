import React, { useState, useRef } from 'react';

/**
 * GooeyInput
 * Inspired by Aceternity UI Gooey Input and Chris Coyier's SVG gooey filter.
 * Uses an SVG feGaussianBlur + feColorMatrix filter to create liquid, organic blob morphing
 * around the input container during focus, hover, and typing interactions.
 */
const GooeyInput = ({
  id,
  type = 'text',
  value = '',
  onChange,
  onKeyDown,
  placeholder = 'Type here...',
  disabled = false,
  className = '',
  inputClassName = '',
  icon: Icon,
  suffix,
  autoComplete = 'off',
  ...props
}) => {
  const [isFocused, setIsFocused] = useState(false);
  const [isHovered, setIsHovered] = useState(false);
  const inputRef = useRef(null);

  return (
    <div className={`relative w-full group ${className}`}>
      {/* Global SVG Gooey Filter Definition */}
      <svg className="absolute w-0 h-0 pointer-events-none" aria-hidden="true" style={{ position: 'absolute', width: 0, height: 0 }}>
        <defs>
          <filter id="aceternity-gooey-filter">
            <feGaussianBlur in="SourceGraphic" stdDeviation="5" result="blur" />
            <feColorMatrix
              in="blur"
              type="matrix"
              values="
                1 0 0 0 0
                0 1 0 0 0
                0 0 1 0 0
                0 0 0 19 -9
              "
              result="gooey"
            />
            <feComposite in="SourceGraphic" in2="gooey" operator="atop" />
          </filter>
        </defs>
      </svg>

      {/* Gooey Liquid Blob Layer (behind the input) */}
      <div 
        className="absolute -inset-1 pointer-events-none overflow-visible transition-opacity duration-300"
        style={{
          filter: 'url(#aceternity-gooey-filter)',
          opacity: isFocused ? 0.9 : (isHovered ? 0.45 : 0),
        }}
      >
        {/* Core fluid backing pill */}
        <div className="absolute inset-1 rounded-xl bg-[#C2410C]/25 dark:bg-[#C2410C]/35 transition-all duration-300 transform scale-[0.99]" />

        {/* Morphing Gooey Blobs */}
        <div 
          className={`absolute -top-1.5 left-6 w-7 h-5 rounded-full bg-[#C2410C]/60 dark:bg-[#C2410C]/70 transition-all duration-500 ease-out ${
            isFocused ? 'translate-x-12 scale-110 opacity-100' : 'translate-x-0 scale-75 opacity-0'
          }`} 
        />
        <div 
          className={`absolute -bottom-1.5 right-8 w-8 h-5 rounded-full bg-[#C2410C]/60 dark:bg-[#C2410C]/70 transition-all duration-500 ease-out ${
            isFocused ? '-translate-x-14 scale-110 opacity-100' : 'translate-x-0 scale-75 opacity-0'
          }`} 
        />
        <div 
          className={`absolute top-1/2 -left-2 -translate-y-1/2 w-4 h-6 rounded-full bg-[#C2410C]/50 dark:bg-[#C2410C]/60 transition-all duration-300 ${
            isFocused ? 'scale-125 opacity-100 -translate-x-1' : 'scale-50 opacity-0'
          }`}
        />
        <div 
          className={`absolute top-1/2 -right-2 -translate-y-1/2 w-4 h-6 rounded-full bg-[#C2410C]/50 dark:bg-[#C2410C]/60 transition-all duration-300 ${
            isFocused ? 'scale-125 opacity-100 translate-x-1' : 'scale-50 opacity-0'
          }`}
        />
      </div>

      {/* Real Input Container */}
      <div 
        onMouseEnter={() => setIsHovered(true)}
        onMouseLeave={() => setIsHovered(false)}
        className={`relative flex items-center w-full rounded-xl transition-all duration-200 border ${
          isFocused 
            ? 'border-[#C2410C] ring-2 ring-[#C2410C]/20 shadow-[0_4px_16px_rgba(194,65,12,0.12)]' 
            : 'border-[#EAE5DE] dark:border-[#2E2A25] hover:border-[#C2410C]/50 shadow-xs'
        } ${disabled ? 'opacity-60 bg-[#FAF8F5] dark:bg-[#25221F] cursor-not-allowed' : 'bg-white dark:bg-[#25221F]'}`}
      >
        {Icon && (
          <div className="pl-3.5 pr-1 text-[#78716C] dark:text-[#A8A29E] flex items-center pointer-events-none">
            <Icon className="w-4 h-4" />
          </div>
        )}

        <input
          ref={inputRef}
          id={id}
          type={type}
          value={value}
          onChange={onChange}
          onKeyDown={onKeyDown}
          onFocus={() => setIsFocused(true)}
          onBlur={() => setIsFocused(false)}
          placeholder={placeholder}
          disabled={disabled}
          autoComplete={autoComplete}
          className={`w-full px-3.5 py-2.5 text-sm font-sans bg-transparent text-[#1C1917] dark:text-[#F5F5F4] placeholder:text-[#78716C]/60 outline-none transition-all ${
            Icon ? 'pl-2' : ''
          } ${inputClassName}`}
          {...props}
        />

        {suffix && (
          <div className="pr-3 pl-1 flex items-center">
            {suffix}
          </div>
        )}
      </div>
    </div>
  );
};

export default GooeyInput;
