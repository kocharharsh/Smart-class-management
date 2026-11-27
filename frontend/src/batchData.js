import catalog from './batchCatalog.json';
import { normalizeBatchId } from './api';

export const BATCH_CATALOG = catalog;

export const YEAR_OPTIONS = [
  { value: '1', label: '1', sublabel: '1st Year (Semester 1 & 2)', badge: 'Year 1', searchText: '1 Year 1 First Year' },
  { value: '2', label: '2', sublabel: '2nd Year (Semester 3 & 4)', badge: 'Year 2', searchText: '2 Year 2 Second Year' },
  { value: '3', label: '3', sublabel: '3rd Year (Semester 5 & 6)', badge: 'Year 3', searchText: '3 Year 3 Third Year' },
  { value: '4', label: '4', sublabel: '4th Year (Semester 7 & 8)', badge: 'Year 4', searchText: '4 Year 4 Fourth Year' },
];

export function getDepartmentsForYear(year) {
  if (!year) return [];
  const yData = catalog[String(year)];
  if (!yData) return [];

  return Object.values(yData).map(d => ({
    value: d.branch,
    code: d.code,
    name: d.name,
    label: `${d.branch} (${d.code})`,
    sublabel: d.name,
    badge: d.code,
    searchText: `${d.branch} ${d.code} ${d.name}`
  }));
}

export function getBatchNumber(batchCode, year, deptCode) {
  if (!batchCode) return '';
  const str = String(batchCode).trim();
  const prefix = `${year}${deptCode}`;
  if (str.startsWith(prefix)) {
    return str.slice(prefix.length);
  }
  if (str.startsWith(`${year} `)) {
    return str.slice(2);
  }
  return str;
}

export function getBatchesForDepartment(year, branch) {
  if (!year || !branch) return [];
  const yData = catalog[String(year)];
  if (!yData || !yData[branch]) return [];
  const dept = yData[branch];

  return (dept.batches || []).map(b => {
    const bNo = getBatchNumber(b, year, dept.code);
    const isGroup = /^\d[A-Z]\d+$/.test(b);

    // Compute numeric alias if last character is a letter (e.g., 1A -> 11, 2B -> 22)
    let numericAlias = '';
    if (/[A-Z]$/.test(bNo)) {
      const charCode = bNo.charCodeAt(bNo.length - 1) - 64; // A -> 1, B -> 2
      if (charCode >= 1 && charCode <= 26) {
        numericAlias = bNo.slice(0, -1) + charCode;
      }
    }

    return {
      value: b,
      batchNo: bNo,
      label: bNo !== b ? `${bNo}  —  ${b}` : b,
      sublabel: isGroup ? `Lecture Group ${bNo}` : (bNo !== b ? `Batch ${bNo}` : 'Special Batch'),
      badge: isGroup ? 'GROUP' : 'BATCH',
      searchText: `${bNo} ${b} ${numericAlias} ${isGroup ? 'group lecture' : ''}`.trim()
    };
  });
}

export function getOnlyBatchesForDepartment(year, branch) {
  if (!year || !branch) return [];
  const yData = catalog[String(year)];
  if (!yData || !yData[branch]) return [];
  const dept = yData[branch];

  return (dept.batches || [])
    .filter(b => !/^\d[A-Z]\d+$/.test(b))
    .map(b => {
      const bNo = getBatchNumber(b, year, dept.code);
      let numericAlias = '';
      if (/[A-Z]$/.test(bNo)) {
        const charCode = bNo.charCodeAt(bNo.length - 1) - 64;
        if (charCode >= 1 && charCode <= 26) {
          numericAlias = bNo.slice(0, -1) + charCode;
        }
      }
      return {
        value: b,
        batchNo: bNo,
        label: bNo !== b ? `${bNo}  —  ${b}` : b,
        sublabel: `Batch ${bNo} (${dept.code})`,
        badge: 'BATCH',
        searchText: `${bNo} ${b} ${numericAlias}`.trim()
      };
    });
}

export function getGroupsForDepartment(year, branch) {
  if (!year || !branch) return [];
  const yData = catalog[String(year)];
  if (!yData || !yData[branch]) return [];
  const dept = yData[branch];

  const groupSet = new Set();
  const options = [];

  (dept.batches || []).forEach(b => {
    let groupCode = '';
    if (/^\d[A-Z]\d+$/.test(b)) {
      groupCode = b;
    } else if (b.length >= 4) {
      groupCode = b.slice(0, 3);
    }
    if (groupCode && !groupSet.has(groupCode)) {
      groupSet.add(groupCode);
      const groupNo = groupCode.slice(2);
      options.push({
        value: groupCode,
        batchNo: groupNo,
        label: `Group ${groupNo}  —  ${groupCode}`,
        sublabel: `${dept.name} Lecture Group`,
        badge: 'GROUP',
        searchText: `Group ${groupNo} ${groupCode} ${dept.code} ${dept.branch}`.trim()
      });
    }
  });

  return options;
}

export function parseBatchCode(input) {
  if (!input) return null;
  const raw = String(input).trim().toUpperCase();
  if (!raw) return null;
  const norm = normalizeBatchId(raw);

  const firstChar = norm.charAt(0);
  if (!['1', '2', '3', '4'].includes(firstChar)) {
    return null;
  }
  const year = firstChar;
  const yearData = catalog[year];
  if (!yearData) return { year, branch: null, code: null, batchCode: norm, batchNo: '' };

  let foundBranch = null;
  let foundInfo = null;

  // 1. Check if raw contains any known branch key (e.g. 3COE1 -> COE)
  for (const [br, info] of Object.entries(yearData)) {
    if (raw.includes(br)) {
      foundBranch = br;
      foundInfo = info;
      break;
    }
  }

  // 2. Check if norm contains department single-letter code at index 1 (e.g. 3C1A -> C)
  if (!foundBranch && norm.length >= 2) {
    const codeChar = norm.charAt(1);
    for (const [br, info] of Object.entries(yearData)) {
      if (info.code === codeChar) {
        foundBranch = br;
        foundInfo = info;
        break;
      }
    }
  }

  // 3. Check if any branch explicitly contains this batch
  if (!foundBranch) {
    for (const [br, info] of Object.entries(yearData)) {
      if (info.batches && (info.batches.includes(norm) || info.batches.includes(raw))) {
        foundBranch = br;
        foundInfo = info;
        break;
      }
    }
  }

  if (!foundBranch) {
    return { year, branch: null, code: null, batchCode: norm, batchNo: '' };
  }

  const batchNo = getBatchNumber(norm, year, foundInfo.code);

  return {
    year,
    branch: foundBranch,
    code: foundInfo.code,
    name: foundInfo.name,
    batchCode: norm,
    batchNo
  };
}
