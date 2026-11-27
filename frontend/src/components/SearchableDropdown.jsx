import React, { useState, useRef, useEffect } from 'react';
import { ChevronDown, X, Check } from 'lucide-react';

const SearchableDropdown = ({
  id,
  label,
  value,
  displayValue,
  onChange,
  onSelect,
  options = [],
  placeholder = 'Select or type...',
  disabled = false,
  className = '',
  inputClassName = '',
}) => {
  const [isOpen, setIsOpen] = useState(false);
  const [isFocused, setIsFocused] = useState(false);
  const [inputValue, setInputValue] = useState('');
  const [highlightedIndex, setHighlightedIndex] = useState(-1);
  const containerRef = useRef(null);
  const inputRef = useRef(null);

  // Sync internal inputValue with external displayValue or value
  useEffect(() => {
    setInputValue(displayValue !== undefined ? displayValue : (value || ''));
  }, [value, displayValue]);

  // Close on outside click
  useEffect(() => {
    const handleOutsideClick = (event) => {
      if (containerRef.current && !containerRef.current.contains(event.target)) {
        setIsOpen(false);
      }
    };
    document.addEventListener('mousedown', handleOutsideClick);
    return () => document.removeEventListener('mousedown', handleOutsideClick);
  }, []);

  // Normalize options array
  const normalizedOptions = options.map(opt => {
    if (typeof opt === 'object' && opt !== null) {
      return opt;
    }
    return { value: String(opt), label: String(opt) };
  });

  const query = inputValue.trim().toLowerCase();
  const filteredOptions = query
    ? normalizedOptions.filter(opt => {
        const valMatch = opt.value && String(opt.value).toLowerCase().includes(query);
        const lblMatch = opt.label && String(opt.label).toLowerCase().includes(query);
        const subMatch = opt.sublabel && String(opt.sublabel).toLowerCase().includes(query);
        const searchMatch = opt.searchText && String(opt.searchText).toLowerCase().includes(query);
        const badgeMatch = opt.badge && String(opt.badge).toLowerCase().includes(query);
        const batchNoMatch = opt.batchNo && String(opt.batchNo).toLowerCase().includes(query);
        return valMatch || lblMatch || subMatch || searchMatch || badgeMatch || batchNoMatch;
      })
    : normalizedOptions;

  const handleInputChange = (e) => {
    const val = e.target.value;
    setInputValue(val);
    if (!isOpen) setIsOpen(true);
    setHighlightedIndex(-1);
    if (onChange) {
      onChange(val);
    }
  };

  const handleOptionSelect = (option) => {
    setInputValue(option.label || option.value);
    setIsOpen(false);
    setHighlightedIndex(-1);
    if (onSelect) {
      onSelect(option);
    } else if (onChange) {
      onChange(option.value);
    }
  };

  const handleClear = (e) => {
    e.stopPropagation();
    setInputValue('');
    if (onChange) onChange('');
    if (onSelect) onSelect(null);
    setIsOpen(false);
    inputRef.current?.focus();
  };

  const handleKeyDown = (e) => {
    if (disabled) return;

    if (e.key === 'ArrowDown') {
      e.preventDefault();
      if (!isOpen) {
        setIsOpen(true);
      } else {
        setHighlightedIndex(prev => 
          prev < filteredOptions.length - 1 ? prev + 1 : 0
        );
      }
    } else if (e.key === 'ArrowUp') {
      e.preventDefault();
      if (!isOpen) {
        setIsOpen(true);
      } else {
        setHighlightedIndex(prev => 
          prev > 0 ? prev - 1 : filteredOptions.length - 1
        );
      }
    } else if (e.key === 'Enter') {
      if (isOpen && highlightedIndex >= 0 && highlightedIndex < filteredOptions.length) {
        e.preventDefault();
        handleOptionSelect(filteredOptions[highlightedIndex]);
      } else if (isOpen && filteredOptions.length === 1) {
        e.preventDefault();
        handleOptionSelect(filteredOptions[0]);
      }
    } else if (e.key === 'Escape') {
      setIsOpen(false);
    }
  };

  return (
    <div ref={containerRef} className={`relative ${className}`}>
      {label && (
        <label htmlFor={id} className="block text-xs font-semibold text-[#1C1917] dark:text-[#F5F5F4] mb-1.5 flex items-center justify-between">
          <span>{label}</span>
        </label>
      )}
      {/* Global SVG Gooey Filter */}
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

      <div className="relative">
        {/* Gooey Liquid Blob Layer */}
        <div 
          className="absolute -inset-1 pointer-events-none overflow-visible transition-opacity duration-300"
          style={{
            filter: 'url(#aceternity-gooey-filter)',
            opacity: (isFocused || isOpen) ? 0.8 : 0,
          }}
        >
          <div className="absolute inset-1 rounded-xl bg-[#C2410C]/25 dark:bg-[#C2410C]/35 transition-all duration-300 transform scale-[0.99]" />
          <div className={`absolute -top-1 left-4 w-6 h-4 rounded-full bg-[#C2410C]/60 transition-all duration-500 ${isFocused || isOpen ? 'translate-x-8 scale-110 opacity-100' : 'scale-50 opacity-0'}`} />
          <div className={`absolute -bottom-1 right-6 w-6 h-4 rounded-full bg-[#C2410C]/60 transition-all duration-500 ${isFocused || isOpen ? '-translate-x-8 scale-110 opacity-100' : 'scale-50 opacity-0'}`} />
        </div>

        <input
          ref={inputRef}
          id={id}
          type="text"
          value={inputValue}
          onChange={handleInputChange}
          onFocus={() => {
            setIsFocused(true);
            if (!disabled) setIsOpen(true);
          }}
          onBlur={() => setIsFocused(false)}
          onClick={() => !disabled && setIsOpen(true)}
          onKeyDown={handleKeyDown}
          placeholder={placeholder}
          disabled={disabled}
          autoComplete="off"
          className={`relative z-10 w-full px-3.5 py-2.5 pr-14 text-sm font-semibold border rounded-xl transition-all outline-none font-sans ${
            disabled 
              ? 'bg-[#FAF8F5] text-[#78716C]/60 border-[#EAE5DE] dark:bg-[#25221F] dark:border-[#2E2A25] cursor-not-allowed'
              : 'bg-white dark:bg-[#1E1B18] border-[#EAE5DE] dark:border-[#2E2A25] text-[#1C1917] dark:text-[#F5F5F4] hover:border-[#C2410C]/40 focus:border-[#C2410C] focus:ring-2 focus:ring-[#C2410C]/20 shadow-[0_2px_8px_rgba(0,0,0,0.02)]'
          } ${inputClassName}`}
        />

        <div className="absolute right-2 top-1/2 -translate-y-1/2 z-20 flex items-center gap-0.5 text-[#78716C] dark:text-[#A8A29E]">
          {inputValue && !disabled && (
            <button
              type="button"
              onClick={handleClear}
              className="p-1 hover:text-[#C2410C] rounded-md hover:bg-[#FAF8F5] dark:hover:bg-[#2E2A25] transition-colors"
              title="Clear"
            >
              <X className="w-3.5 h-3.5" />
            </button>
          )}
          <button
            type="button"
            onClick={() => !disabled && setIsOpen(!isOpen)}
            className="p-1 hover:text-[#C2410C] rounded-md hover:bg-[#FAF8F5] dark:hover:bg-[#2E2A25] transition-colors cursor-pointer"
            tabIndex={-1}
            title="Toggle dropdown"
          >
            <ChevronDown className={`w-4 h-4 transition-transform duration-200 ${isOpen ? 'rotate-180 text-[#C2410C]' : ''}`} />
          </button>
        </div>
      </div>

      {/* Dropdown Options Popup */}
      {isOpen && !disabled && (
        <div className="absolute z-50 left-0 right-0 mt-1.5 max-h-64 overflow-y-auto bg-white dark:bg-[#1E1B18] rounded-xl shadow-[0_10px_30px_rgba(0,0,0,0.08)] border border-[#EAE5DE] dark:border-[#2E2A25] p-1 divide-y divide-[#EAE5DE]/40 dark:divide-[#2E2A25] focus:outline-none animate-in fade-in zoom-in-95 duration-150">
          {filteredOptions.length > 0 ? (
            filteredOptions.map((opt, idx) => {
              const isSelected = opt.value === value || opt.label === inputValue;
              const isHighlighted = idx === highlightedIndex;

              return (
                <div
                  key={opt.value || idx}
                  onMouseDown={(e) => {
                    // Prevent blur on input before click registers
                    e.preventDefault();
                    handleOptionSelect(opt);
                  }}
                  onMouseEnter={() => setHighlightedIndex(idx)}
                  className={`px-3 py-2 text-xs rounded-lg cursor-pointer flex items-center justify-between transition-colors font-sans ${
                    isHighlighted ? 'bg-[#FAF8F5] dark:bg-[#342F2A] text-[#C2410C] dark:text-[#FED7AA]' : 'hover:bg-[#FAF8F5] dark:hover:bg-[#342F2A] text-[#1C1917] dark:text-[#F5F5F4]'
                  } ${isSelected ? 'font-semibold text-[#C2410C] dark:text-[#FDBA74] bg-[#C2410C]/10 dark:bg-[#C2410C]/25' : ''}`}
                >
                  <div className="flex flex-col gap-0.5 truncate mr-2">
                    <div className="flex items-center gap-2">
                      {opt.badge && (
                        <span className="px-1.5 py-0.5 text-[10px] font-semibold rounded bg-[#EAE5DE]/70 text-[#78716C] dark:bg-[#2E2A25] dark:text-[#A8A29E] uppercase tracking-wider">
                          {opt.badge}
                        </span>
                      )}
                      <span className="truncate font-semibold">{opt.label}</span>
                    </div>
                    {opt.sublabel && (
                      <span className="text-[11px] text-[#78716C] dark:text-[#A8A29E] font-normal truncate">
                        {opt.sublabel}
                      </span>
                    )}
                  </div>
                  {isSelected && (
                    <Check className="w-3.5 h-3.5 text-[#C2410C] dark:text-[#FDBA74] flex-shrink-0" />
                  )}
                </div>
              );
            })
          ) : (
            <div className="px-3 py-3 text-xs text-[#78716C] dark:text-[#A8A29E] text-center italic font-sans">
              No matching options found
            </div>
          )}
        </div>
      )}
    </div>
  );
};

export default SearchableDropdown;
