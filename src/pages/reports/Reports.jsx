import React, { useContext, useState, useEffect, useMemo } from 'react';
import { AppContext } from '../../context/AppContext';
import {
  getConfigForClassGender,
  getTailoringCostRate,
  formatCurrency
} from '../../utils/calculations';
import { api } from '../../services/endpoints';
import {
  Printer, Download, FileText, School, MapPin, Map,
  Globe, Users, Shirt, BookOpen, BookMarked,
  Settings, SlidersHorizontal, ChevronDown, ChevronUp
} from 'lucide-react';
import GovtAnnexureMatrix from '../../components/GovtAnnexureMatrix';

const Reports = ({ defaultSubReport = 'uniform', fixedSubReport = null, fixedSyllabus = null }) => {
  const {
    regions, zones, schools, studentCounts,
    uniformConfigurations, tailoringCosts, uniformItems, classLevels,
    textbooks, textbookDistributions, casteCategories,
    notebookRequirements, notebookDistributions, notebookItems, schoolBenefitSettings, notebookConfigurations
  } = useContext(AppContext);

  const baseReport = fixedSubReport || 'uniform';

  // Report Category: 'uniform' | 'textbooks' | 'caste' | 'excel'
  const [subReport, setSubReport] = useState(fixedSubReport || defaultSubReport);

  // View Scope Tab: 'school' | 'zone' | 'region' | 'overall'
  const [activeTab, setActiveTab] = useState('school');

  // Scope Selectors
  const [selectedSchoolId, setSelectedSchoolId] = useState('');
  const [selectedZoneId, setSelectedZoneId] = useState('');
  const [selectedRegionId, setSelectedRegionId] = useState('');

  // Filters
  const [classFilter, setClassFilter] = useState('All');
  const [casteFilter, setCasteFilter] = useState('All');
  const [genderFilter, setGenderFilter] = useState('All');
  const [textbookSyllabusFilter, setTextbookSyllabusFilter] = useState(fixedSyllabus || 'NCERT');

  // Advanced Filters / Inputs
  const [showGovtSchools, setShowGovtSchools] = useState(true);
  const [showAidedSchools, setShowAidedSchools] = useState(true);
  const [additionalStudentsPct, setAdditionalStudentsPct] = useState(0); // e.g., 5 for 5%
  const [uniformPairsMultiplier, setUniformPairsMultiplier] = useState(2); // 2 or 3
  const [textbookDiscountPct, setTextbookDiscountPct] = useState(0); // e.g., 10 for 10%
  
  // Budget Inputs (Allotted Amount)
  const [budgetAllotment, setBudgetAllotment] = useState({
    PDY: { OEBC: 0, SC: 0 },
    KKL: { OEBC: 0, SC: 0 },
    MAHE: { OEBC: 0, SC: 0 },
    YANAM: { OEBC: 0, SC: 0 }
  });

  // Custom Columns Checklist State
  const [visibleUniformCols, setVisibleUniformCols] = useState({
    classId: true,
    boys: true,
    girls: true,
    total: true,
    item: true,
    cloth: true,
    cost: true
  });

  const [visibleTextbookCols, setVisibleTextbookCols] = useState({
    code: true,
    name: true,
    syllabus: true,
    classId: true,
    rate: true,
    targetTotal: true,
    targetCost: true,
    oldStock: true,
    netRequirement: true,
    netRequirementCost: true,
    distributedTotal: true,
    distributedCost: true,
    availableTotal: true,
    pendingTotal: true,
    status: true
  });

  const [visibleNotebookCols, setVisibleNotebookCols] = useState({
    name: true,
    cost: true,
    targetTotal: true,
    targetCost: true,
    oldStock: true,
    netRequirement: true,
    netRequirementCost: true,
    distributedTotal: true,
    distributedCost: true,
    availableTotal: true,
    pendingTotal: true,
    status: true
  });

  const [visibleCasteCols, setVisibleCasteCols] = useState({
    classId: true,
    casteName: true,
    boys: true,
    girls: true,
    total: true,
    cloth: true,
    cost: true,
    bookTarget: true
  });

  // Annexure State
  const [annexureCategory, setAnnexureCategory] = useState('uniform'); // 'uniform' | 'textbook_ncert' | 'textbook_samacheer' | 'notebook'
  const [selectedAnnexureItems, setSelectedAnnexureItems] = useState({});

  // UI States
  const [showAdvancedFilters, setShowAdvancedFilters] = useState(false);
  const [showColumnsMenu, setShowColumnsMenu] = useState(false);

  // Sync subReport and sheet when route props change
  useEffect(() => {
    setSubReport(fixedSubReport || defaultSubReport);
  }, [fixedSubReport, defaultSubReport]);

  // Sync selectors
  useEffect(() => {
    if (schools.length > 0 && !selectedSchoolId) {
      setSelectedSchoolId(schools[0].id);
    }
  }, [schools, selectedSchoolId]);

  useEffect(() => {
    if (zones.length > 0 && !selectedZoneId) {
      setSelectedZoneId(zones[0].id);
    }
  }, [zones, selectedZoneId]);

  useEffect(() => {
    if (regions.length > 0 && !selectedRegionId) {
      setSelectedRegionId(regions[0].id);
    }
  }, [regions, selectedRegionId]);

  // Handle default column lists
  const uniformColumnsList = [
    { key: 'classId', label: 'Class' },
    { key: 'boys', label: 'Boys' },
    { key: 'girls', label: 'Girls' },
    { key: 'total', label: 'Total' },
    { key: 'item', label: 'Uniform Item' },
    { key: 'cloth', label: 'Cloth Req. (M)' },
    { key: 'cost', label: 'Stitching Cost' }
  ];

  const textbookColumnsList = [
    { key: 'code', label: 'Code' },
    { key: 'name', label: 'Book Title' },
    { key: 'syllabus', label: 'Syllabus' },
    { key: 'classId', label: 'Class' },
    { key: 'rate', label: 'Cost per Book' },
    { key: 'targetTotal', label: 'Target Req.' },
    { key: 'targetCost', label: 'Required Cost' },
    { key: 'oldStock', label: 'Old Stock' },
    { key: 'netRequirement', label: 'Net Req.' },
    { key: 'netRequirementCost', label: 'Net Needed Cost' },
    { key: 'distributedTotal', label: 'Distributed' },
    { key: 'distributedCost', label: 'Distributed Cost' },
    { key: 'availableTotal', label: 'Available' },
    { key: 'pendingTotal', label: 'Pending' },
    { key: 'status', label: 'Completion %' }
  ];

  const notebookColumnsList = [
    { key: 'name', label: 'Notebook Type' },
    { key: 'cost', label: 'Cost per Unit' },
    { key: 'targetTotal', label: 'Target Req.' },
    { key: 'targetCost', label: 'Required Cost' },
    { key: 'oldStock', label: 'Old Stock' },
    { key: 'netRequirement', label: 'Net Req.' },
    { key: 'netRequirementCost', label: 'Net Needed Cost' },
    { key: 'distributedTotal', label: 'Distributed' },
    { key: 'distributedCost', label: 'Distributed Cost' },
    { key: 'availableTotal', label: 'Available' },
    { key: 'pendingTotal', label: 'Pending' },
    { key: 'status', label: 'Completion %' }
  ];

  const casteColumnsList = [
    { key: 'classId', label: 'Class' },
    { key: 'casteName', label: 'Caste' },
    { key: 'boys', label: 'Boys' },
    { key: 'girls', label: 'Girls' },
    { key: 'total', label: 'Total Students' },
    { key: 'cloth', label: 'Cloth Req. (M)' },
    { key: 'cost', label: 'Stitching Cost' },
    { key: 'bookTarget', label: 'Book Target' }
  ];

  // Print Handler
  const handlePrint = () => {
    window.print();
  };



  // Scope Helper
  const getActiveScopeSchools = () => {
    let schoolsInScope = [];
    if (activeTab === 'school') {
      const activeSchool = schools.find(s => s.id === selectedSchoolId);
      if (activeSchool) schoolsInScope = [activeSchool];
    } else if (activeTab === 'zone') {
      const activeZone = zones.find(z => z.id === selectedZoneId);
      if (activeZone) schoolsInScope = schools.filter(s => s.zoneId === activeZone.id);
    } else if (activeTab === 'region') {
      const activeRegion = regions.find(r => r.id === selectedRegionId);
      if (activeRegion) {
        const zoneIds = zones.filter(z => z.regionId === activeRegion.id).map(z => z.id);
        schoolsInScope = schools.filter(s => zoneIds.includes(s.zoneId));
      }
    } else {
      schoolsInScope = schools;
    }

    schoolsInScope = schoolsInScope.filter(s => {
      if (s.schoolType === 'GOVT' && !showGovtSchools) return false;
      if (s.schoolType === 'AIDED' && !showAidedSchools) return false;
      return true;
    });

    return schoolsInScope;
  };

  // --- Calculations: Uniform ---
  const getFilteredUniformData = () => {
    const schoolsInScope = getActiveScopeSchools();
    const schoolIds = new Set(schoolsInScope.map(s => s.id));

    // Filter student counts
    let filteredCounts = studentCounts.filter(sc => schoolIds.has(sc.schoolId));
    if (classFilter !== 'All') {
      filteredCounts = filteredCounts.filter(sc => sc.classId === classFilter);
    }

    let grandTotalBoys = 0;
    let grandTotalGirls = 0;
    let grandTotalCloth = 0;
    let grandTotalCost = 0;

    const classStudentRows = classLevels.map(classLvl => {
      const classId = classLvl.name;
      const classCounts = filteredCounts.filter(sc => sc.classId === classId);

      let boys = 0;
      let girls = 0;

      classCounts.forEach(sc => {
        let b = 0;
        let g = 0;

        if (casteFilter === 'All') {
          b = sc.boysCount || 0;
          g = sc.girlsCount || 0;
        } else {
          const casteCounts = sc.casteCounts?.[casteFilter] || { boysCount: 0, girlsCount: 0 };
          b = casteCounts.boysCount || 0;
          g = casteCounts.girlsCount || 0;
        }

        if (genderFilter === 'Boys') {
          g = 0;
        } else if (genderFilter === 'Girls') {
          b = 0;
        }

        boys += b;
        girls += g;
      });

      if (additionalStudentsPct > 0) {
        boys = Math.ceil(boys * (1 + additionalStudentsPct / 100));
        girls = Math.ceil(girls * (1 + additionalStudentsPct / 100));
      }

      grandTotalBoys += boys;
      grandTotalGirls += girls;

      // Calculate items requirements for this class row
      const itemMap = {};
      const boysItemsMap = {};
      const girlsItemsMap = {};
      uniformItems.forEach(item => {
        itemMap[item.id] = { id: item.id, name: item.name, meter: 0, cost: 0 };
        boysItemsMap[item.id] = { id: item.id, name: item.name, meter: 0, cost: 0 };
        girlsItemsMap[item.id] = { id: item.id, name: item.name, meter: 0, cost: 0 };
      });

      if (boys > 0) {
        const config = getConfigForClassGender(uniformConfigurations, classId, 'Boys');
        if (config && config.items) {
          config.items.forEach(cItem => {
            if (itemMap[cItem.itemId]) {
              const meter = boys * (cItem.meter || 0) * uniformPairsMultiplier;
              const cost = boys * getTailoringCostRate(tailoringCosts, classId, 'Boys', cItem.itemId) * uniformPairsMultiplier;
              itemMap[cItem.itemId].meter += meter;
              itemMap[cItem.itemId].cost += cost;
              boysItemsMap[cItem.itemId].meter += meter;
              boysItemsMap[cItem.itemId].cost += cost;
            }
          });
        }
      }

      if (girls > 0) {
        const config = getConfigForClassGender(uniformConfigurations, classId, 'Girls');
        if (config && config.items) {
          config.items.forEach(cItem => {
            if (itemMap[cItem.itemId]) {
              const meter = girls * (cItem.meter || 0) * uniformPairsMultiplier;
              const cost = girls * getTailoringCostRate(tailoringCosts, classId, 'Girls', cItem.itemId) * uniformPairsMultiplier;
              itemMap[cItem.itemId].meter += meter;
              itemMap[cItem.itemId].cost += cost;
              girlsItemsMap[cItem.itemId].meter += meter;
              girlsItemsMap[cItem.itemId].cost += cost;
            }
          });
        }
      }

      const activeItems = Object.values(itemMap)
        .map(i => ({ ...i, meter: Math.round(i.meter * 100) / 100 }))
        .filter(i => i.meter > 0 || i.cost > 0);
      const activeBoysItems = Object.values(boysItemsMap)
        .map(i => ({ ...i, meter: Math.round(i.meter * 100) / 100 }))
        .filter(i => i.meter > 0 || i.cost > 0);
      const activeGirlsItems = Object.values(girlsItemsMap)
        .map(i => ({ ...i, meter: Math.round(i.meter * 100) / 100 }))
        .filter(i => i.meter > 0 || i.cost > 0);
      let classCloth = 0;
      let classCost = 0;
      activeItems.forEach(i => {
        classCloth += i.meter;
        classCost += i.cost;
      });

      classCloth = Math.round(classCloth * 100) / 100;
      classCost = Math.round(classCost * 100) / 100;

      grandTotalCloth += classCloth;
      grandTotalCost += classCost;

      return {
        classId,
        boys,
        girls,
        total: boys + girls,
        items: activeItems,
        boysItems: activeBoysItems,
        girlsItems: activeGirlsItems,
        cloth: classCloth,
        cost: classCost
      };
    }).filter(row => row.total > 0 || classFilter === 'All');

    return {
      rows: classStudentRows,
      totalBoys: grandTotalBoys,
      totalGirls: grandTotalGirls,
      totalStudents: grandTotalBoys + grandTotalGirls,
      totalCloth: Math.round(grandTotalCloth * 100) / 100,
      totalCost: Math.round(grandTotalCost * 100) / 100
    };
  };

  // --- Calculations: Textbook ---
  const getFilteredTextbookData = () => {
    const schoolsInScope = getActiveScopeSchools();
    const schoolIds = new Set(schoolsInScope.map(s => s.id));

    let tbs = textbooks;
    const activeTextbookSyllabus = fixedSyllabus || textbookSyllabusFilter;
    if (activeTextbookSyllabus !== 'All') {
      tbs = tbs.filter(tb => tb.syllabus === activeTextbookSyllabus);
    }
    if (classFilter !== 'All') {
      tbs = tbs.filter(tb => tb.classId === classFilter);
    }

    let totalTarget = 0;
    let totalOldStock = 0;
    let totalDistributed = 0;
    let totalAvailable = 0;
    let totalNetRequirement = 0;
    let totalPending = 0;

    let totalTargetCost = 0;
    let totalOldStockCost = 0;
    let totalDistributedCost = 0;
    let totalNetRequirementCost = 0;
    let totalPendingCost = 0;

    const booksReport = tbs.map(tb => {
      let targetBoys = 0;
      let targetGirls = 0;

      schoolsInScope.forEach(school => {
        const sc = studentCounts.find(c => c.schoolId === school.id && c.classId === tb.classId);
        if (sc) {
          let b = 0;
          let g = 0;
          if (casteFilter === 'All') {
            b = sc.boysCount || 0;
            g = sc.girlsCount || 0;
          } else {
            const casteCounts = sc.casteCounts?.[casteFilter] || { boysCount: 0, girlsCount: 0 };
            b = casteCounts.boysCount || 0;
            g = casteCounts.girlsCount || 0;
          }

          if (genderFilter === 'Boys') {
            g = 0;
          } else if (genderFilter === 'Girls') {
            b = 0;
          }

          targetBoys += b;
          targetGirls += g;
        }
      });

      if (additionalStudentsPct > 0) {
        targetBoys = Math.ceil(targetBoys * (1 + additionalStudentsPct / 100));
        targetGirls = Math.ceil(targetGirls * (1 + additionalStudentsPct / 100));
      }

      const targetTotal = targetBoys + targetGirls;

      let oldStock = 0;
      let distributedBoys = 0;
      let distributedGirls = 0;

      textbookDistributions.forEach(td => {
        if (td.textbookId === tb.id && schoolIds.has(td.schoolId)) {
          oldStock += td.oldStock || 0;
          if (genderFilter !== 'Girls') distributedBoys += td.boysCount || 0;
          if (genderFilter !== 'Boys') distributedGirls += td.girlsCount || 0;
        }
      });

      const distributedTotal = distributedBoys + distributedGirls;
      const availableTotal = oldStock + distributedTotal;
      const netRequirement = Math.max(0, targetTotal - oldStock);
      const pendingTotal = Math.max(0, targetTotal - availableTotal);

      const baseRate = parseFloat(tb.rate) || 0;
      const rate = baseRate * (1 - textbookDiscountPct / 100);
      const targetCost = targetTotal * rate;
      const oldStockCost = oldStock * rate;
      const distributedCost = distributedTotal * rate;
      const netRequirementCost = netRequirement * rate;
      const pendingCost = pendingTotal * rate;

      totalTarget += targetTotal;
      totalOldStock += oldStock;
      totalDistributed += distributedTotal;
      totalAvailable += availableTotal;
      totalNetRequirement += netRequirement;
      totalPending += pendingTotal;

      totalTargetCost += targetCost;
      totalOldStockCost += oldStockCost;
      totalDistributedCost += distributedCost;
      totalNetRequirementCost += netRequirementCost;
      totalPendingCost += pendingCost;

      return {
        id: tb.id,
        code: tb.code,
        name: tb.name,
        syllabus: tb.syllabus,
        classId: tb.classId,
        subject: tb.subject,
        medium: tb.medium,
        targetTotal,
        oldStock,
        netRequirement,
        distributedTotal,
        availableTotal,
        pendingTotal,
        rate,
        targetCost,
        oldStockCost,
        netRequirementCost,
        distributedCost,
        pendingCost
      };
    });

    return {
      books: booksReport,
      totalTarget,
      totalOldStock,
      totalDistributed,
      totalAvailable,
      totalNetRequirement,
      totalPending,
      totalTargetCost,
      totalOldStockCost,
      totalDistributedCost,
      totalNetRequirementCost,
      totalPendingCost
    };
  };

  // --- Calculations: Notebook ---
  const getFilteredNotebookData = () => {
    const schoolsInScope = getActiveScopeSchools();
    const schoolIds = new Set(schoolsInScope.map(s => s.id));

    const activeCurriculum = fixedSyllabus || textbookSyllabusFilter;

    // Filter eligible schools
    const eligibleSchoolIds = new Set(
      schoolBenefitSettings
        .filter(s => s.notebookEnabled && (activeCurriculum === 'NCERT' ? s.ncertEnabled : s.samacheerEnabled) && schoolIds.has(s.schoolId))
        .map(s => s.schoolId)
    );
    const eligibleSchools = schoolsInScope.filter(s => eligibleSchoolIds.has(s.id));
    const eligibleSchoolIdsSet = new Set(eligibleSchools.map(s => s.id));

    let activeItems = (notebookItems || []).filter(i => i.status !== 'Inactive');

    let totalTarget = 0;
    let totalOldStock = 0;
    let totalDistributed = 0;
    let totalAvailable = 0;
    let totalNetRequirement = 0;
    let totalPending = 0;

    let totalTargetCost = 0;
    let totalOldStockCost = 0;
    let totalDistributedCost = 0;
    let totalNetRequirementCost = 0;
    let totalPendingCost = 0;

    const notebooksReport = activeItems.map(item => {
      let targetTotal = 0;

      eligibleSchools.forEach(school => {
        const configs = notebookConfigurations.filter(c => c.curriculum === activeCurriculum);
        configs.forEach(config => {
          const itemConfig = config.items?.find(ci => ci.notebookItemId === item.id);
          if (!itemConfig) return;

          if (classFilter !== 'All' && config.classId !== classFilter) return;

          const sc = studentCounts.find(c => c.schoolId === school.id && c.classId === config.classId);
          if (sc) {
            let b = 0;
            let g = 0;
            if (casteFilter === 'All') {
              b = sc.boysCount || 0;
              g = sc.girlsCount || 0;
            } else {
              const casteCounts = sc.casteCounts?.[casteFilter] || { boysCount: 0, girlsCount: 0 };
              b = casteCounts.boysCount || 0;
              g = casteCounts.girlsCount || 0;
            }

            if (genderFilter === 'Boys') g = 0;
            if (genderFilter === 'Girls') b = 0;

            if (config.gender === 'Boys') {
              targetTotal += b * itemConfig.quantity;
            } else if (config.gender === 'Girls') {
              targetTotal += g * itemConfig.quantity;
            } else if (config.gender === 'Both') {
              targetTotal += (b + g) * itemConfig.quantity;
            }
          }
        });
      });

      let oldStock = 0;
      let distributedTotal = 0;

      notebookDistributions.forEach(nd => {
        if (nd.notebookItemId === item.id && eligibleSchoolIdsSet.has(nd.schoolId)) {
          if (classFilter !== 'All' && nd.classLevel !== classFilter) return;

          oldStock += nd.oldStock || 0;

          let distTotal = nd.distributedQuantity || nd.quantity || 0;

          // Approximate gender split if needed
          if (genderFilter !== 'All') {
            const bCount = nd.boysCount || 0;
            const gCount = nd.girlsCount || 0;
            const totalCount = bCount + gCount;
            if (totalCount > 0) {
              if (genderFilter === 'Boys') distTotal = Math.round((bCount / totalCount) * distTotal);
              else if (genderFilter === 'Girls') distTotal = Math.round((gCount / totalCount) * distTotal);
            }
          }

          distributedTotal += distTotal;
        }
      });

      const availableTotal = oldStock + distributedTotal;
      const netRequirement = Math.max(0, targetTotal - oldStock);
      const pendingTotal = Math.max(0, targetTotal - availableTotal);

      const rate = parseFloat(item.cost) || 0;
      const targetCost = targetTotal * rate;
      const oldStockCost = oldStock * rate;
      const distributedCost = distributedTotal * rate;
      const netRequirementCost = netRequirement * rate;
      const pendingCost = pendingTotal * rate;

      totalTarget += targetTotal;
      totalOldStock += oldStock;
      totalDistributed += distributedTotal;
      totalAvailable += availableTotal;
      totalNetRequirement += netRequirement;
      totalPending += pendingTotal;

      totalTargetCost += targetCost;
      totalOldStockCost += oldStockCost;
      totalDistributedCost += distributedCost;
      totalNetRequirementCost += netRequirementCost;
      totalPendingCost += pendingCost;

      return {
        id: item.id,
        name: item.name,
        cost: rate,
        targetTotal,
        oldStock,
        netRequirement,
        distributedTotal,
        availableTotal,
        pendingTotal,
        targetCost,
        oldStockCost,
        netRequirementCost,
        distributedCost,
        pendingCost
      };
    });

    return {
      notebooks: notebooksReport,
      totalTarget,
      totalOldStock,
      totalDistributed,
      totalAvailable,
      totalNetRequirement,
      totalPending,
      totalTargetCost,
      totalOldStockCost,
      totalDistributedCost,
      totalNetRequirementCost,
      totalPendingCost
    };
  };

  // --- Calculations: Caste-wise ---
  const getCasteWiseData = () => {
    const schoolsInScope = getActiveScopeSchools();
    const schoolIds = new Set(schoolsInScope.map(s => s.id));

    const targetClasses = classFilter === 'All' ? classLevels : classLevels.filter(c => c.name === classFilter);
    const targetCastes = casteFilter === 'All' ? casteCategories : casteCategories.filter(c => String(c.id) === String(casteFilter));

    let grandTotalBoys = 0;
    let grandTotalGirls = 0;
    let grandTotalStudents = 0;
    let grandTotalCloth = 0;
    let grandTotalCost = 0;
    let grandTotalBookTarget = 0;

    const rows = [];

    targetClasses.forEach(classLvl => {
      const classId = classLvl.name;

      targetCastes.forEach(casteCat => {
        let boys = 0;
        let girls = 0;

        studentCounts.forEach(sc => {
          if (sc.classId === classId && schoolIds.has(sc.schoolId)) {
            const casteCounts = sc.casteCounts?.[casteCat.id] || { boysCount: 0, girlsCount: 0 };
            boys += casteCounts.boysCount || 0;
            girls += casteCounts.girlsCount || 0;
          }
        });

        if (genderFilter === 'Boys') {
          girls = 0;
        } else if (genderFilter === 'Girls') {
          boys = 0;
        }

        const total = boys + girls;
        if (total === 0) return;

        let cloth = 0;
        let cost = 0;

        if (boys > 0) {
          const config = getConfigForClassGender(uniformConfigurations, classId, 'Boys');
          if (config && config.items) {
            config.items.forEach(cItem => {
              cloth += boys * (cItem.meter || 0);
              cost += boys * getTailoringCostRate(tailoringCosts, classId, 'Boys', cItem.itemId);
            });
          }
        }

        if (girls > 0) {
          const config = getConfigForClassGender(uniformConfigurations, classId, 'Girls');
          if (config && config.items) {
            config.items.forEach(cItem => {
              cloth += girls * (cItem.meter || 0);
              cost += girls * getTailoringCostRate(tailoringCosts, classId, 'Girls', cItem.itemId);
            });
          }
        }

        const textbooksInClass = textbooks.filter(tb => tb.classId === classId && (fixedSyllabus || textbookSyllabusFilter === 'All' || tb.syllabus === (fixedSyllabus || textbookSyllabusFilter)));
        const bookTarget = total * textbooksInClass.length;

        grandTotalBoys += boys;
        grandTotalGirls += girls;
        grandTotalStudents += total;
        grandTotalCloth += cloth;
        grandTotalCost += cost;
        grandTotalBookTarget += bookTarget;

        rows.push({
          classId,
          casteName: casteCat.name,
          boys,
          girls,
          total,
          cloth,
          cost,
          bookTarget
        });
      });
    });

    return {
      rows,
      totalBoys: grandTotalBoys,
      totalGirls: grandTotalGirls,
      totalStudents: grandTotalStudents,
      totalCloth: grandTotalCloth,
      totalCost: grandTotalCost,
      totalBookTarget: grandTotalBookTarget
    };
  };

  // --- Export CSV Handler ---
  const handleExportCSV = () => {
    let csvContent = "data:text/csv;charset=utf-8,";
    let filename = "";

    const activeSchoolName = schools.find(s => s.id === selectedSchoolId)?.name || 'All';
    const cleanFileName = (str) => str.replace(/\s+/g, '_');

    if (subReport === 'uniform') {
      filename = `Uniform_Report_${activeTab}_${cleanFileName(activeSchoolName)}.csv`;
      const data = getFilteredUniformData();

      // Header columns
      const headers = uniformColumnsList.filter(col => visibleUniformCols[col.key]).map(col => `"${col.label}"`);
      csvContent += headers.join(",") + "\r\n";

      // Rows
      data.rows.forEach(row => {
        const line = [];
        if (visibleUniformCols.classId) line.push(`"${row.classId}"`);
        if (visibleUniformCols.boys) line.push(`"${row.boys}"`);
        if (visibleUniformCols.girls) line.push(`"${row.girls}"`);
        if (visibleUniformCols.total) line.push(`"${row.total}"`);
        if (visibleUniformCols.item) line.push(`"${row.items.map(i => i.name).join(' | ')}"`);
        if (visibleUniformCols.cloth) line.push(`"${row.cloth.toFixed(2)}"`);
        if (visibleUniformCols.cost) line.push(`"${row.cost}"`);
        csvContent += line.join(",") + "\r\n";
      });

      // Totals
      const totalLine = [];
      if (visibleUniformCols.classId) totalLine.push(`"TOTAL"`);
      if (visibleUniformCols.boys) totalLine.push(`"${data.totalBoys}"`);
      if (visibleUniformCols.girls) totalLine.push(`"${data.totalGirls}"`);
      if (visibleUniformCols.total) totalLine.push(`"${data.totalStudents}"`);
      if (visibleUniformCols.item) totalLine.push(`""`);
      if (visibleUniformCols.cloth) totalLine.push(`"${data.totalCloth.toFixed(2)}"`);
      if (visibleUniformCols.cost) totalLine.push(`"${data.totalCost}"`);
      csvContent += totalLine.join(",") + "\r\n";

    } else if (subReport === 'textbooks') {
      filename = `${fixedSyllabus || textbookSyllabusFilter}_Textbooks_Report_${activeTab}_${cleanFileName(activeSchoolName)}.csv`;
      const data = getFilteredTextbookData();

      const headers = textbookColumnsList.filter(col => visibleTextbookCols[col.key]).map(col => `"${col.label}"`);
      csvContent += headers.join(",") + "\r\n";

      data.books.forEach(book => {
        const line = [];
        if (visibleTextbookCols.code) line.push(`"${book.code}"`);
        if (visibleTextbookCols.name) line.push(`"${book.name}"`);
        if (visibleTextbookCols.syllabus) line.push(`"${book.syllabus}"`);
        if (visibleTextbookCols.classId) line.push(`"${book.classId}"`);
        if (visibleTextbookCols.rate) line.push(`"${book.rate}"`);
        if (visibleTextbookCols.targetTotal) line.push(`"${book.targetTotal}"`);
        if (visibleTextbookCols.targetCost) line.push(`"${book.targetCost}"`);
        if (visibleTextbookCols.oldStock) line.push(`"${book.oldStock}"`);
        if (visibleTextbookCols.netRequirement) line.push(`"${book.netRequirement}"`);
        if (visibleTextbookCols.netRequirementCost) line.push(`"${book.netRequirementCost}"`);
        if (visibleTextbookCols.distributedTotal) line.push(`"${book.distributedTotal}"`);
        if (visibleTextbookCols.distributedCost) line.push(`"${book.distributedCost}"`);
        if (visibleTextbookCols.availableTotal) line.push(`"${book.availableTotal}"`);
        if (visibleTextbookCols.pendingTotal) line.push(`"${book.pendingTotal}"`);
        if (visibleTextbookCols.status) {
          const comp = book.targetTotal > 0 ? Math.min(100, Math.round((book.distributedTotal / book.targetTotal) * 100)) : 0;
          line.push(`"${comp}%"`);
        }
        csvContent += line.join(",") + "\r\n";
      });

      const totalLine = [];
      if (visibleTextbookCols.code) totalLine.push(`"TOTAL"`);
      if (visibleTextbookCols.name) totalLine.push(`""`);
      if (visibleTextbookCols.syllabus) totalLine.push(`""`);
      if (visibleTextbookCols.classId) totalLine.push(`""`);
      if (visibleTextbookCols.rate) totalLine.push(`""`);
      if (visibleTextbookCols.targetTotal) totalLine.push(`"${data.totalTarget}"`);
      if (visibleTextbookCols.targetCost) totalLine.push(`"${data.totalTargetCost}"`);
      if (visibleTextbookCols.oldStock) totalLine.push(`"${data.totalOldStock}"`);
      if (visibleTextbookCols.netRequirement) totalLine.push(`"${data.totalNetRequirement}"`);
      if (visibleTextbookCols.netRequirementCost) totalLine.push(`"${data.totalNetRequirementCost}"`);
      if (visibleTextbookCols.distributedTotal) totalLine.push(`"${data.totalDistributed}"`);
      if (visibleTextbookCols.distributedCost) totalLine.push(`"${data.totalDistributedCost}"`);
      if (visibleTextbookCols.availableTotal) totalLine.push(`"${data.totalAvailable}"`);
      if (visibleTextbookCols.pendingTotal) totalLine.push(`"${data.totalPending}"`);
      if (visibleTextbookCols.status) {
        const comp = data.totalTarget > 0 ? Math.min(100, Math.round((data.totalDistributed / data.totalTarget) * 100)) : 0;
        totalLine.push(`"${comp}%"`);
      }
      csvContent += totalLine.join(",") + "\r\n";

    } else if (subReport === 'notebooks') {
      filename = `${fixedSyllabus || textbookSyllabusFilter}_Notebooks_Report_${activeTab}_${cleanFileName(activeSchoolName)}.csv`;
      const data = getFilteredNotebookData();

      const headers = notebookColumnsList.filter(col => visibleNotebookCols[col.key]).map(col => `"${col.label}"`);
      csvContent += headers.join(",") + "\r\n";

      data.notebooks.forEach(book => {
        const line = [];
        if (visibleNotebookCols.name) line.push(`"${book.name}"`);
        if (visibleNotebookCols.cost) line.push(`"${book.cost}"`);
        if (visibleNotebookCols.targetTotal) line.push(`"${book.targetTotal}"`);
        if (visibleNotebookCols.targetCost) line.push(`"${book.targetCost}"`);
        if (visibleNotebookCols.oldStock) line.push(`"${book.oldStock}"`);
        if (visibleNotebookCols.netRequirement) line.push(`"${book.netRequirement}"`);
        if (visibleNotebookCols.netRequirementCost) line.push(`"${book.netRequirementCost}"`);
        if (visibleNotebookCols.distributedTotal) line.push(`"${book.distributedTotal}"`);
        if (visibleNotebookCols.distributedCost) line.push(`"${book.distributedCost}"`);
        if (visibleNotebookCols.availableTotal) line.push(`"${book.availableTotal}"`);
        if (visibleNotebookCols.pendingTotal) line.push(`"${book.pendingTotal}"`);
        if (visibleNotebookCols.status) {
          const comp = book.targetTotal > 0 ? Math.min(100, Math.round((book.distributedTotal / book.targetTotal) * 100)) : 0;
          line.push(`"${comp}%"`);
        }
        csvContent += line.join(",") + "\r\n";
      });

      const totalLine = [];
      if (visibleNotebookCols.name) totalLine.push(`"TOTAL"`);
      if (visibleNotebookCols.cost) totalLine.push(`""`);
      if (visibleNotebookCols.targetTotal) totalLine.push(`"${data.totalTarget}"`);
      if (visibleNotebookCols.targetCost) totalLine.push(`"${data.totalTargetCost}"`);
      if (visibleNotebookCols.oldStock) totalLine.push(`"${data.totalOldStock}"`);
      if (visibleNotebookCols.netRequirement) totalLine.push(`"${data.totalNetRequirement}"`);
      if (visibleNotebookCols.netRequirementCost) totalLine.push(`"${data.totalNetRequirementCost}"`);
      if (visibleNotebookCols.distributedTotal) totalLine.push(`"${data.totalDistributed}"`);
      if (visibleNotebookCols.distributedCost) totalLine.push(`"${data.totalDistributedCost}"`);
      if (visibleNotebookCols.availableTotal) totalLine.push(`"${data.totalAvailable}"`);
      if (visibleNotebookCols.pendingTotal) totalLine.push(`"${data.totalPending}"`);
      if (visibleNotebookCols.status) {
        const comp = data.totalTarget > 0 ? Math.min(100, Math.round((data.totalDistributed / data.totalTarget) * 100)) : 0;
        totalLine.push(`"${comp}%"`);
      }
      csvContent += totalLine.join(",") + "\r\n";

    } else if (subReport === 'caste') {
      filename = `Caste_Wise_Allocation_Report_${activeTab}.csv`;
      const data = getCasteWiseData();

      const headers = casteColumnsList.filter(col => visibleCasteCols[col.key]).map(col => `"${col.label}"`);
      csvContent += headers.join(",") + "\r\n";

      data.rows.forEach(row => {
        const line = [];
        if (visibleCasteCols.classId) line.push(`"${row.classId}"`);
        if (visibleCasteCols.casteName) line.push(`"${row.casteName}"`);
        if (visibleCasteCols.boys) line.push(`"${row.boys}"`);
        if (visibleCasteCols.girls) line.push(`"${row.girls}"`);
        if (visibleCasteCols.total) line.push(`"${row.total}"`);
        if (visibleCasteCols.cloth) line.push(`"${row.cloth.toFixed(2)}"`);
        if (visibleCasteCols.cost) line.push(`"${row.cost}"`);
        if (visibleCasteCols.bookTarget) line.push(`"${row.bookTarget}"`);
        csvContent += line.join(",") + "\r\n";
      });

      const totalLine = [];
      if (visibleCasteCols.classId) totalLine.push(`"TOTAL"`);
      if (visibleCasteCols.casteName) totalLine.push(`""`);
      if (visibleCasteCols.boys) totalLine.push(`"${data.totalBoys}"`);
      if (visibleCasteCols.girls) totalLine.push(`"${data.totalGirls}"`);
      if (visibleCasteCols.total) totalLine.push(`"${data.totalStudents}"`);
      if (visibleCasteCols.cloth) totalLine.push(`"${data.totalCloth.toFixed(2)}"`);
      if (visibleCasteCols.cost) totalLine.push(`"${data.totalCost}"`);
      if (visibleCasteCols.bookTarget) totalLine.push(`"${data.totalBookTarget}"`);
      csvContent += totalLine.join(",") + "\r\n";
    }

    const encodedUri = encodeURI(csvContent);
    const link = document.createElement("a");
    link.setAttribute("href", encodedUri);
    link.setAttribute("download", filename);
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
  };

  const [annexurePage, setAnnexurePage] = useState(1);
  const annexureItemsPerPage = 10;

  // --- Generate Annexure Data ---
  const annexureTableData = useMemo(() => {
    let columns = [];
    let rows = [];

    const schoolsInScope = getActiveScopeSchools();

    if (annexureCategory === 'uniform') {
      const selectedIds = Object.keys(selectedAnnexureItems).filter(k => selectedAnnexureItems[k]);
      const selectedItems = uniformItems.filter(i => selectedIds.includes(String(i.id)));
      
      columns = ['School Name', 'Class', 'Boys Count', 'Girls Count', 'Total Students'];
      selectedItems.forEach(i => columns.push(`${i.name} (Boys)`, `${i.name} (Girls)`));

      schoolsInScope.forEach(school => {
        classLevels.forEach(classLvl => {
          if (classFilter !== 'All' && classLvl.name !== classFilter) return;

          const sc = studentCounts.find(c => c.schoolId === school.id && c.classId === classLvl.name);
          if (!sc) return;

          let b = 0;
          let g = 0;
          if (casteFilter === 'All') {
            b = sc.boysCount || 0;
            g = sc.girlsCount || 0;
          } else {
            const casteCounts = sc.casteCounts?.[casteFilter] || { boysCount: 0, girlsCount: 0 };
            b = casteCounts.boysCount || 0;
            g = casteCounts.girlsCount || 0;
          }

          if (genderFilter === 'Boys') g = 0;
          if (genderFilter === 'Girls') b = 0;

          if (additionalStudentsPct > 0) {
            b = Math.ceil(b * (1 + additionalStudentsPct / 100));
            g = Math.ceil(g * (1 + additionalStudentsPct / 100));
          }

          if (b === 0 && g === 0) return;

          let rowData = [school.name, classLvl.name, b, g, b + g];

          const boysConfig = getConfigForClassGender(uniformConfigurations, classLvl.name, 'Boys');
          const girlsConfig = getConfigForClassGender(uniformConfigurations, classLvl.name, 'Girls');

          selectedItems.forEach(i => {
            let boysItemCount = 0;
            let girlsItemCount = 0;

            if (boysConfig && boysConfig.items.some(ci => ci.itemId === i.id)) {
              boysItemCount = b * uniformPairsMultiplier;
            }
            if (girlsConfig && girlsConfig.items.some(ci => ci.itemId === i.id)) {
              girlsItemCount = g * uniformPairsMultiplier;
            }
            rowData.push(boysItemCount, girlsItemCount);
          });

          rows.push(rowData);
        });
      });

    } else if (annexureCategory.startsWith('textbook')) {
      const syllabus = annexureCategory === 'textbook_ncert' ? 'NCERT' : 'Samacheer';
      const selectedIds = Object.keys(selectedAnnexureItems).filter(k => selectedAnnexureItems[k]);
      const selectedBooks = textbooks.filter(t => t.syllabus === syllabus && selectedIds.includes(String(t.id)));

      columns = ['School Name', 'Class', 'Boys Count', 'Girls Count', 'Total Students'];
      selectedBooks.forEach(b => columns.push(`${b.name} (Class ${b.classId})`));

      schoolsInScope.forEach(school => {
        classLevels.forEach(classLvl => {
          if (classFilter !== 'All' && classLvl.name !== classFilter) return;

          const sc = studentCounts.find(c => c.schoolId === school.id && c.classId === classLvl.name);
          if (!sc) return;

          let b = 0;
          let g = 0;
          if (casteFilter === 'All') {
            b = sc.boysCount || 0;
            g = sc.girlsCount || 0;
          } else {
            const casteCounts = sc.casteCounts?.[casteFilter] || { boysCount: 0, girlsCount: 0 };
            b = casteCounts.boysCount || 0;
            g = casteCounts.girlsCount || 0;
          }

          if (genderFilter === 'Boys') g = 0;
          if (genderFilter === 'Girls') b = 0;

          if (b === 0 && g === 0) return;

          let rowData = [school.name, classLvl.name, b, g, b + g];

          selectedBooks.forEach(bItem => {
            if (String(bItem.classId) === String(classLvl.name)) {
              rowData.push(b + g);
            } else {
              rowData.push(0);
            }
          });
          rows.push(rowData);
        });
      });

    } else if (annexureCategory === 'notebook') {
      const selectedIds = Object.keys(selectedAnnexureItems).filter(k => selectedAnnexureItems[k]);
      const selectedNbs = notebookItems.filter(i => selectedIds.includes(String(i.id)));

      columns = ['School Name', 'Class', 'Boys Count', 'Girls Count', 'Total Students'];
      selectedNbs.forEach(b => columns.push(b.name));

      schoolsInScope.forEach(school => {
        classLevels.forEach(classLvl => {
          if (classFilter !== 'All' && classLvl.name !== classFilter) return;

          const sc = studentCounts.find(c => c.schoolId === school.id && c.classId === classLvl.name);
          if (!sc) return;

          let b = 0;
          let g = 0;
          if (casteFilter === 'All') {
            b = sc.boysCount || 0;
            g = sc.girlsCount || 0;
          } else {
            const casteCounts = sc.casteCounts?.[casteFilter] || { boysCount: 0, girlsCount: 0 };
            b = casteCounts.boysCount || 0;
            g = casteCounts.girlsCount || 0;
          }

          if (genderFilter === 'Boys') g = 0;
          if (genderFilter === 'Girls') b = 0;

          if (b === 0 && g === 0) return;

          let rowData = [school.name, classLvl.name, b, g, b + g];

          const curriculum = fixedSyllabus || textbookSyllabusFilter;
          const configs = notebookConfigurations.filter(c => c.curriculum === curriculum && c.classId === classLvl.name);
          
          selectedNbs.forEach(nbItem => {
            let reqCount = 0;
            configs.forEach(config => {
              config.items?.forEach(ci => {
                if (ci.notebookItemId === nbItem.id) {
                  if (config.gender === 'Boys') {
                    reqCount += b * ci.quantity;
                  } else if (config.gender === 'Girls') {
                    reqCount += g * ci.quantity;
                  } else if (config.gender === 'Both') {
                    reqCount += (b + g) * ci.quantity;
                  }
                }
              });
            });
            rowData.push(reqCount);
          });
          rows.push(rowData);
        });
      });
    }

    return { columns, rows };
  }, [
    annexureCategory, selectedAnnexureItems, classLevels, getActiveScopeSchools, studentCounts,
    classFilter, casteFilter, genderFilter, additionalStudentsPct, uniformPairsMultiplier,
    uniformConfigurations, textbooks, notebookItems, notebookConfigurations, fixedSyllabus, textbookSyllabusFilter, uniformItems
  ]);

  const generateAnnexureExcel = () => {
    let csvContent = "data:text/csv;charset=utf-8,";
    const schoolsInScope = getActiveScopeSchools();
    const activeSchoolName = schoolsInScope.length === 1 ? schoolsInScope[0].name : 'Aggregate';
    const filename = `Govt_Annexure_${annexureCategory}_${activeTab}_${activeSchoolName.replace(/[^a-zA-Z0-9]/g, '_')}.csv`;

    const { columns, rows } = annexureTableData;
    csvContent += columns.map(c => `"${c}"`).join(",") + "\r\n";
    rows.forEach(r => {
      csvContent += r.map(cell => `"${cell}"`).join(",") + "\r\n";
    });

    const encodedUri = encodeURI(csvContent);
    const link = document.createElement("a");
    link.setAttribute("href", encodedUri);
    link.setAttribute("download", filename);
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
  };

  // Run Calculations
  const uniformData = getFilteredUniformData();
  const textbookData = getFilteredTextbookData();
  const notebookData = getFilteredNotebookData();
  const casteData = getCasteWiseData();

  // Helper toggle functions
  const toggleAllUniformCols = (val) => {
    setVisibleUniformCols(prev => {
      const copy = {};
      Object.keys(prev).forEach(k => copy[k] = val);
      return copy;
    });
  };

  const toggleAllTextbookCols = (val) => {
    setVisibleTextbookCols(prev => {
      const copy = {};
      Object.keys(prev).forEach(k => copy[k] = val);
      return copy;
    });
  };

  const toggleAllNotebookCols = (val) => {
    setVisibleNotebookCols(prev => {
      const copy = {};
      Object.keys(prev).forEach(k => copy[k] = val);
      return copy;
    });
  };

  const toggleAllCasteCols = (val) => {
    setVisibleCasteCols(prev => {
      const copy = {};
      Object.keys(prev).forEach(k => copy[k] = val);
      return copy;
    });
  };

  return (
    <div className="page-fade-in" style={{ padding: '8px' }}>
      <div className="page-header" style={{ marginBottom: '24px' }}>
        <div className="page-title-group">
          <h1 style={{ fontSize: '1.8rem', fontWeight: '800', display: 'flex', alignItems: 'center', gap: '10px' }}>
            <FileText size={28} style={{ color: 'var(--primary)' }} />
            <span>
              {subReport === 'uniform' ? 'Uniform Ledger Reports' :
                subReport === 'textbooks' ? `${textbookSyllabusFilter} Textbook Reports` :
                  subReport === 'notebooks' ? `${textbookSyllabusFilter} Notebook Reports` :
                    'NoteBook report'}
            </span>
          </h1>
          <p style={{ color: 'var(--text-muted)' }}>Generate customized tabular distribution logs, print outputs, or export to CSV spreadsheet files.</p>
        </div>
      </div>

      {/* Workspace Subreport Selector (Only if not fixed by route) */}
      {!fixedSubReport && (
        <div style={{ display: 'flex', gap: '8px', marginBottom: '24px', padding: '6px', background: '#f8fafc', borderRadius: '12px', overflowX: 'auto', border: '1px solid var(--border-color)' }}>
          <button
            type="button"
            className={`btn ${subReport === 'uniform' ? 'btn-primary' : ''}`}
            style={{ padding: '10px 16px', fontSize: '0.9rem', borderRadius: '8px', border: 'none', background: subReport === 'uniform' ? 'var(--primary)' : 'transparent', color: subReport === 'uniform' ? 'white' : 'var(--text-main)', fontWeight: subReport === 'uniform' ? '600' : '500' }}
            onClick={() => setSubReport('uniform')}
          >
            <Shirt size={16} style={{ marginRight: '6px', verticalAlign: 'text-bottom' }} />
            Uniforms
          </button>
          <button
            type="button"
            className={`btn ${subReport === 'textbooks' ? 'btn-primary' : ''}`}
            style={{ padding: '10px 16px', fontSize: '0.9rem', borderRadius: '8px', border: 'none', background: subReport === 'textbooks' ? 'var(--primary)' : 'transparent', color: subReport === 'textbooks' ? 'white' : 'var(--text-main)', fontWeight: subReport === 'textbooks' ? '600' : '500' }}
            onClick={() => setSubReport('textbooks')}
          >
            <BookOpen size={16} style={{ marginRight: '6px', verticalAlign: 'text-bottom' }} />
            Textbooks
          </button>
          <button
            type="button"
            className={`btn ${subReport === 'notebooks' ? 'btn-primary' : ''}`}
            style={{ padding: '10px 16px', fontSize: '0.9rem', borderRadius: '8px', border: 'none', background: subReport === 'notebooks' ? 'var(--primary)' : 'transparent', color: subReport === 'notebooks' ? 'white' : 'var(--text-main)', fontWeight: subReport === 'notebooks' ? '600' : '500' }}
            onClick={() => setSubReport('notebooks')}
          >
            <BookMarked size={16} style={{ marginRight: '6px', verticalAlign: 'text-bottom' }} />
            Notebooks
          </button>
          <button
            type="button"
            className={`btn ${subReport === 'caste' ? 'btn-primary' : ''}`}
            style={{ padding: '10px 16px', fontSize: '0.9rem', borderRadius: '8px', border: 'none', background: subReport === 'caste' ? 'var(--primary)' : 'transparent', color: subReport === 'caste' ? 'white' : 'var(--text-main)', fontWeight: subReport === 'caste' ? '600' : '500' }}
            onClick={() => setSubReport('caste')}
          >
            <Users size={16} style={{ marginRight: '6px', verticalAlign: 'text-bottom' }} />
            Caste Breakdown
          </button>
          <button
            type="button"
            className={`btn ${subReport === 'annexure' ? 'btn-primary' : ''}`}
            style={{ padding: '10px 16px', fontSize: '0.9rem', borderRadius: '8px', border: 'none', background: subReport === 'annexure' ? 'var(--primary)' : 'transparent', color: subReport === 'annexure' ? 'white' : 'var(--text-main)', fontWeight: subReport === 'annexure' ? '600' : '500' }}
            onClick={() => setSubReport('annexure')}
          >
            <FileText size={16} style={{ marginRight: '6px', verticalAlign: 'text-bottom' }} />
            Govt Annexure
          </button>
        </div>
      )}

      {/* Tabs for active Scope */}
      <div className="tab-headers" style={{ marginBottom: '20px' }}>
        <button className={`tab-btn ${activeTab === 'school' ? 'active' : ''}`} onClick={() => setActiveTab('school')}>
          <School size={15} style={{ marginRight: '6px', verticalAlign: 'middle' }} /> School-wise
        </button>
        <button className={`tab-btn ${activeTab === 'zone' ? 'active' : ''}`} onClick={() => setActiveTab('zone')}>
          <MapPin size={15} style={{ marginRight: '6px', verticalAlign: 'middle' }} /> Zone-wise
        </button>
        <button className={`tab-btn ${activeTab === 'region' ? 'active' : ''}`} onClick={() => setActiveTab('region')}>
          <Map size={15} style={{ marginRight: '6px', verticalAlign: 'middle' }} /> Region-wise
        </button>
        <button className={`tab-btn ${activeTab === 'overall' ? 'active' : ''}`} onClick={() => setActiveTab('overall')}>
          <Globe size={15} style={{ marginRight: '6px', verticalAlign: 'middle' }} /> Overall Summary
        </button>
        {subReport !== 'caste' && subReport !== 'annexure' && (
          <button className={`tab-btn ${activeTab === 'matrix' ? 'active' : ''}`} onClick={() => setActiveTab('matrix')}>
            <FileText size={15} style={{ marginRight: '6px', verticalAlign: 'middle' }} /> Requirement Matrix
          </button>
        )}
      </div>

      {/* Modernized Report Builder Panel */}
      <div className="controls-panel card" style={{ background: '#ffffff', borderRadius: '16px', border: '1px solid var(--border-color)', marginBottom: '24px', display: 'flex', flexDirection: 'column', overflow: 'visible' }}>
        
        <div style={{ padding: '20px 24px', borderBottom: '1px solid var(--border-color)', display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '16px' }}>
          <h4 style={{ fontSize: '1.05rem', fontWeight: '700', margin: 0, display: 'flex', alignItems: 'center', gap: '8px' }}>
            <Settings size={18} style={{ color: 'var(--text-muted)' }} />
            Report Configuration
          </h4>

          {/* Action buttons moved to top header for better visibility */}
          {subReport !== 'annexure' && (
            <div style={{ display: 'flex', gap: '12px' }}>
              <button className="btn btn-secondary" onClick={handlePrint} style={{ padding: '8px 16px', fontSize: '0.85rem' }}>
                <Printer size={15} /> Print / PDF
              </button>
              <button className="btn btn-primary" onClick={handleExportCSV} style={{ padding: '8px 16px', fontSize: '0.85rem' }}>
                <Download size={15} /> Export CSV
              </button>
              
              {/* Column Visibility Dropdown Trigger */}
              <div style={{ position: 'relative' }}>
                <button 
                  className="btn btn-secondary" 
                  onClick={() => setShowColumnsMenu(!showColumnsMenu)}
                  style={{ padding: '8px 16px', fontSize: '0.85rem', display: 'flex', alignItems: 'center', gap: '6px', background: showColumnsMenu ? 'var(--bg-hover)' : '' }}
                >
                  <SlidersHorizontal size={15} /> Columns {showColumnsMenu ? <ChevronUp size={14} /> : <ChevronDown size={14} />}
                </button>

                {/* Dropdown Menu */}
                {showColumnsMenu && (
                  <div style={{ position: 'absolute', top: 'calc(100% + 8px)', right: 0, width: '280px', background: 'white', borderRadius: '12px', border: '1px solid var(--border-color)', boxShadow: '0 10px 25px rgba(0,0,0,0.1)', zIndex: 100, padding: '16px', maxHeight: '400px', overflowY: 'auto' }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', marginBottom: '12px', paddingBottom: '8px', borderBottom: '1px solid var(--border-color)' }}>
                      <span style={{ fontWeight: '600', fontSize: '0.85rem' }}>Visible Columns</span>
                      <div style={{ display: 'flex', gap: '8px' }}>
                        <button style={{ background: 'none', border: 'none', color: 'var(--primary)', cursor: 'pointer', fontSize: '0.75rem' }} onClick={() => {
                          if (subReport === 'uniform') toggleAllUniformCols(true);
                          else if (subReport === 'textbooks') toggleAllTextbookCols(true);
                          else if (subReport === 'notebooks') toggleAllNotebookCols(true);
                          else toggleAllCasteCols(true);
                        }}>All</button>
                        <button style={{ background: 'none', border: 'none', color: 'var(--accent-rose)', cursor: 'pointer', fontSize: '0.75rem' }} onClick={() => {
                          if (subReport === 'uniform') toggleAllUniformCols(false);
                          else if (subReport === 'textbooks') toggleAllTextbookCols(false);
                          else if (subReport === 'notebooks') toggleAllNotebookCols(false);
                          else toggleAllCasteCols(false);
                        }}>None</button>
                      </div>
                    </div>
                    
                    <div style={{ display: 'flex', flexDirection: 'column', gap: '8px' }}>
                      {subReport === 'uniform' && uniformColumnsList.map(col => (
                        <label key={col.key} style={{ display: 'flex', alignItems: 'center', gap: '8px', fontSize: '0.85rem', cursor: 'pointer' }}>
                          <input type="checkbox" checked={!!visibleUniformCols[col.key]} onChange={e => setVisibleUniformCols(prev => ({ ...prev, [col.key]: e.target.checked }))} style={{ width: '16px', height: '16px' }} />
                          {col.label}
                        </label>
                      ))}
                      {subReport === 'textbooks' && textbookColumnsList.map(col => (
                        <label key={col.key} style={{ display: 'flex', alignItems: 'center', gap: '8px', fontSize: '0.85rem', cursor: 'pointer' }}>
                          <input type="checkbox" checked={!!visibleTextbookCols[col.key]} onChange={e => setVisibleTextbookCols(prev => ({ ...prev, [col.key]: e.target.checked }))} style={{ width: '16px', height: '16px' }} />
                          {col.label}
                        </label>
                      ))}
                      {subReport === 'notebooks' && notebookColumnsList.map(col => (
                        <label key={col.key} style={{ display: 'flex', alignItems: 'center', gap: '8px', fontSize: '0.85rem', cursor: 'pointer' }}>
                          <input type="checkbox" checked={!!visibleNotebookCols[col.key]} onChange={e => setVisibleNotebookCols(prev => ({ ...prev, [col.key]: e.target.checked }))} style={{ width: '16px', height: '16px' }} />
                          {col.label}
                        </label>
                      ))}
                      {subReport === 'caste' && casteColumnsList.map(col => (
                        <label key={col.key} style={{ display: 'flex', alignItems: 'center', gap: '8px', fontSize: '0.85rem', cursor: 'pointer' }}>
                          <input type="checkbox" checked={!!visibleCasteCols[col.key]} onChange={e => setVisibleCasteCols(prev => ({ ...prev, [col.key]: e.target.checked }))} style={{ width: '16px', height: '16px' }} />
                          {col.label}
                        </label>
                      ))}
                    </div>
                  </div>
                )}
              </div>
            </div>
          )}
        </div>

        <div style={{ padding: '24px', display: 'flex', flexDirection: 'column', gap: '20px' }}>
          
          {/* Primary Filters Section */}
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: '16px' }}>
            {/* Scope Selection */}
            {activeTab === 'school' && (
              <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
                <span style={{ fontSize: '0.75rem', fontWeight: '600', color: 'var(--text-muted)' }}>Target School:</span>
                <select className="select-filter" style={{ minWidth: '220px' }} value={selectedSchoolId} onChange={e => setSelectedSchoolId(e.target.value)}>
                  {schools.map(s => <option key={s.id} value={s.id}>{s.name} ({s.code})</option>)}
                </select>
              </div>
            )}

            {activeTab === 'zone' && (
              <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
                <span style={{ fontSize: '0.75rem', fontWeight: '600', color: 'var(--text-muted)' }}>Target Zone:</span>
                <select className="select-filter" style={{ minWidth: '220px' }} value={selectedZoneId} onChange={e => setSelectedZoneId(e.target.value)}>
                  {zones.map(z => <option key={z.id} value={z.id}>{z.name} ({z.code})</option>)}
                </select>
              </div>
            )}

            {activeTab === 'region' && (
              <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
                <span style={{ fontSize: '0.75rem', fontWeight: '600', color: 'var(--text-muted)' }}>Target Region:</span>
                <select className="select-filter" style={{ minWidth: '220px' }} value={selectedRegionId} onChange={e => setSelectedRegionId(e.target.value)}>
                  {regions.map(r => <option key={r.id} value={r.id}>{r.name} ({r.code})</option>)}
                </select>
              </div>
            )}

            {/* Class Filter */}
            <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
              <span style={{ fontSize: '0.75rem', fontWeight: '600', color: 'var(--text-muted)' }}>Class Level:</span>
              <select className="select-filter" style={{ minWidth: '150px' }} value={classFilter} onChange={e => setClassFilter(e.target.value)}>
                <option value="All">All Classes</option>
                {classLevels.map(c => <option key={c.id} value={c.name}>{c.name}</option>)}
              </select>
            </div>

            {/* Caste Filter */}
            <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
              <span style={{ fontSize: '0.75rem', fontWeight: '600', color: 'var(--text-muted)' }}>Caste Category:</span>
              <select className="select-filter" style={{ minWidth: '150px' }} value={casteFilter} onChange={e => setCasteFilter(e.target.value)}>
                <option value="All">All Castes</option>
                {casteCategories.map(c => <option key={c.id} value={c.id}>{c.name}</option>)}
              </select>
            </div>

            {/* Gender Filter */}
            <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
              <span style={{ fontSize: '0.75rem', fontWeight: '600', color: 'var(--text-muted)' }}>Gender:</span>
              <select className="select-filter" style={{ minWidth: '130px' }} value={genderFilter} onChange={e => setGenderFilter(e.target.value)}>
                <option value="All">All Genders</option>
                <option value="Boys">Boys only</option>
                <option value="Girls">Girls only</option>
              </select>
            </div>

            {/* Syllabus Filter (Textbooks/Notebooks only) */}
            {(subReport === 'textbooks' || subReport === 'notebooks') && !fixedSyllabus && (
              <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
                <span style={{ fontSize: '0.75rem', fontWeight: '600', color: 'var(--text-muted)' }}>Syllabus:</span>
                <select className="select-filter" style={{ minWidth: '150px' }} value={textbookSyllabusFilter} onChange={e => setTextbookSyllabusFilter(e.target.value)}>
                  <option value="NCERT">NCERT Syllabus</option>
                  <option value="Samacheer">Samacheer Kalvi</option>
                  <option value="All">Combined View</option>
                </select>
              </div>
            )}
          </div>

          {/* Advanced Filters Section */}
          <div style={{ borderTop: '1px solid var(--border-color)', paddingTop: '16px' }}>
            <button 
              className="btn btn-secondary" 
              onClick={() => setShowAdvancedFilters(!showAdvancedFilters)}
              style={{ padding: '6px 12px', fontSize: '0.8rem', display: 'flex', alignItems: 'center', gap: '6px', background: 'transparent', border: 'none', color: 'var(--text-muted)' }}
            >
              {showAdvancedFilters ? 'Hide Advanced Options' : 'Show Advanced Options'} {showAdvancedFilters ? <ChevronUp size={14} /> : <ChevronDown size={14} />}
            </button>
            
            {showAdvancedFilters && (
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: '16px', marginTop: '16px', padding: '16px', background: '#f8fafc', borderRadius: '12px' }}>
                <div style={{ display: 'flex', flexDirection: 'column', gap: '8px' }}>
                  <span style={{ fontSize: '0.75rem', fontWeight: '600', color: 'var(--text-muted)' }}>School Type:</span>
                  <div style={{ display: 'flex', gap: '12px' }}>
                    <label style={{ display: 'flex', alignItems: 'center', gap: '4px', fontSize: '0.85rem' }}>
                      <input type="checkbox" checked={showGovtSchools} onChange={e => setShowGovtSchools(e.target.checked)} />
                      Government
                    </label>
                    <label style={{ display: 'flex', alignItems: 'center', gap: '4px', fontSize: '0.85rem' }}>
                      <input type="checkbox" checked={showAidedSchools} onChange={e => setShowAidedSchools(e.target.checked)} />
                      Govt-Aided
                    </label>
                  </div>
                </div>
                
                <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
                  <span style={{ fontSize: '0.75rem', fontWeight: '600', color: 'var(--text-muted)' }}>Add Students (%):</span>
                  <input type="number" min="0" max="100" className="select-filter" style={{ minWidth: '120px' }} value={additionalStudentsPct} onChange={e => setAdditionalStudentsPct(Number(e.target.value))} placeholder="e.g. 5" />
                </div>
                
                {subReport === 'uniform' && (
                  <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
                    <span style={{ fontSize: '0.75rem', fontWeight: '600', color: 'var(--text-muted)' }}>Uniform Pairs:</span>
                    <select className="select-filter" style={{ minWidth: '130px' }} value={uniformPairsMultiplier} onChange={e => setUniformPairsMultiplier(Number(e.target.value))}>
                      <option value={1}>1 Pair</option>
                      <option value={2}>2 Pairs</option>
                      <option value={3}>3 Pairs</option>
                    </select>
                  </div>
                )}
                
                {subReport === 'textbooks' && (
                  <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
                    <span style={{ fontSize: '0.75rem', fontWeight: '600', color: 'var(--text-muted)' }}>Discount (%):</span>
                    <input type="number" min="0" max="100" className="select-filter" style={{ minWidth: '120px' }} value={textbookDiscountPct} onChange={e => setTextbookDiscountPct(Number(e.target.value))} placeholder="e.g. 10" />
                  </div>
                )}
              </div>
            )}
          </div>
        </div>
      </div>

      {/* --- REPORT VIEW CONTAINER --- */}
      <div id="printable-report" className="card" style={{ padding: '32px', borderRadius: '16px', border: '1px solid var(--border-color)' }}>

        {/* Printable Header */}
        <div className="report-header-print">
          <h2>DSE DISTRIBUTION REPORT CARD</h2>
          <p>Scope: {activeTab === 'school' ? schools.find(s => s.id === selectedSchoolId)?.name : activeTab} • Generated: {new Date().toLocaleDateString()}</p>
        </div>

        {/* School Context Badge info */}
        {activeTab === 'school' && schools.find(s => s.id === selectedSchoolId) && (
          <div className="report-section" style={{ background: '#f8fafc', padding: '16px', borderRadius: '10px', marginBottom: '20px', border: '1px solid var(--border-color)', fontSize: '0.875rem' }}>
            {(() => {
              const activeSchool = schools.find(s => s.id === selectedSchoolId);
              const z = zones.find(zo => zo.id === activeSchool.zoneId);
              const r = z ? regions.find(re => re.id === z.regionId) : null;
              return (
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(200px, 1fr))', gap: '10px' }}>
                  <div><strong>School:</strong> {activeSchool.name} ({activeSchool.code})</div>
                  <div><strong>Location:</strong> {activeSchool.village || 'N/A'}, {activeSchool.district || 'N/A'}</div>
                  <div><strong>Zone/Region:</strong> {z?.name || 'N/A'} / {r?.name || 'N/A'}</div>
                  <div><strong>Contact:</strong> {activeSchool.contactPerson || 'N/A'} ({activeSchool.mobileNumber || 'N/A'})</div>
                </div>
              );
            })()}
          </div>
        )}

        {/* --- SUBREPORT TAB 1: UNIFORMS --- */}
        {activeTab !== 'matrix' && subReport === 'uniform' && (
          <div>
            <h3 style={{ fontSize: '1.1rem', fontWeight: '700', marginBottom: '16px', display: 'flex', alignItems: 'center', gap: '8px' }}>
              <Shirt size={18} style={{ color: 'var(--accent-rose)' }} />
              <span>Uniform Cloth & Stitching Allocations</span>
            </h3>

            <div className="table-container" style={{ overflowX: 'auto', border: '1px solid var(--border-color)', borderRadius: '10px' }}>
              <table className="data-table">
                <thead>
                  <tr>
                    {uniformColumnsList.map(col => visibleUniformCols[col.key] && (
                      <th key={col.key}>{col.label}</th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {uniformData.rows.length === 0 ? (
                    <tr>
                      <td colSpan={Object.values(visibleUniformCols).filter(Boolean).length} className="empty-state">
                        No student count or uniform requirement metrics match active query filters.
                      </td>
                    </tr>
                  ) : (
                    uniformData.rows.map((row, idx) => (
                      <tr key={idx}>
                        {visibleUniformCols.classId && <td><strong>{row.classId}</strong></td>}
                        {visibleUniformCols.boys && <td style={{ color: '#2563eb', fontWeight: '500' }}>{row.boys}</td>}
                        {visibleUniformCols.girls && <td style={{ color: '#db2777', fontWeight: '500' }}>{row.girls}</td>}
                        {visibleUniformCols.total && <td><strong>{row.total}</strong></td>}
                        {visibleUniformCols.item && (
                          <td style={{ fontSize: '0.825rem', padding: '10px 14px' }}>
                            {row.boysItems && row.boysItems.length > 0 && (
                              <div style={{ marginBottom: '6px', display: 'flex', alignItems: 'center', flexWrap: 'wrap', gap: '4px' }}>
                                <span style={{ color: '#2563eb', fontSize: '0.72rem', fontWeight: '700', textTransform: 'uppercase', width: '46px', display: 'inline-block' }}>Boys:</span>
                                {row.boysItems.map(item => (
                                  <span key={item.id} style={{ display: 'inline-block', background: 'rgba(37, 99, 235, 0.05)', color: '#1e40af', padding: '2px 6px', borderRadius: '4px', fontWeight: '600', border: '1px solid rgba(37, 99, 235, 0.1)', fontSize: '0.75rem' }}>
                                    {item.name} ({item.meter}m)
                                  </span>
                                ))}
                              </div>
                            )}
                            {row.girlsItems && row.girlsItems.length > 0 && (
                              <div style={{ display: 'flex', alignItems: 'center', flexWrap: 'wrap', gap: '4px' }}>
                                <span style={{ color: '#db2777', fontSize: '0.72rem', fontWeight: '700', textTransform: 'uppercase', width: '46px', display: 'inline-block' }}>Girls:</span>
                                {row.girlsItems.map(item => (
                                  <span key={item.id} style={{ display: 'inline-block', background: 'rgba(219, 39, 119, 0.05)', color: '#9d174d', padding: '2px 6px', borderRadius: '4px', fontWeight: '600', border: '1px solid rgba(219, 39, 119, 0.1)', fontSize: '0.75rem' }}>
                                    {item.name} ({item.meter}m)
                                  </span>
                                ))}
                              </div>
                            )}
                            {(!row.boysItems || row.boysItems.length === 0) && (!row.girlsItems || row.girlsItems.length === 0) && (
                              <span style={{ color: 'var(--text-muted)' }}>No configurations mapped</span>
                            )}
                          </td>
                        )}
                        {visibleUniformCols.cloth && <td>{row.cloth.toFixed(2)} M</td>}
                        {visibleUniformCols.cost && <td style={{ fontWeight: '600', color: 'var(--primary)' }}>{formatCurrency(row.cost)}</td>}
                      </tr>
                    ))
                  )}

                  {/* Totals row */}
                  {uniformData.rows.length > 0 && (
                    <tr style={{ background: '#f8fafc', fontWeight: '800', borderTop: '2px solid var(--border-color)' }}>
                      {visibleUniformCols.classId && <td>TOTALS</td>}
                      {visibleUniformCols.boys && <td style={{ color: '#2563eb' }}>{uniformData.totalBoys}</td>}
                      {visibleUniformCols.girls && <td style={{ color: '#db2777' }}>{uniformData.totalGirls}</td>}
                      {visibleUniformCols.total && <td>{uniformData.totalStudents}</td>}
                      {visibleUniformCols.item && <td>-</td>}
                      {visibleUniformCols.cloth && <td>{uniformData.totalCloth.toFixed(2)} M</td>}
                      {visibleUniformCols.cost && <td style={{ color: '#0d9488', fontSize: '0.95rem' }}>{formatCurrency(uniformData.totalCost)}</td>}
                    </tr>
                  )}
                </tbody>
              </table>
            </div>
          </div>
        )}

        {/* --- SUBREPORT TAB 2: TEXTBOOKS --- */}
        {activeTab !== 'matrix' && subReport === 'textbooks' && (
          <div>
            <h3 style={{ fontSize: '1.1rem', fontWeight: '700', marginBottom: '16px', display: 'flex', alignItems: 'center', gap: '8px' }}>
              <BookOpen size={18} style={{ color: 'var(--primary)' }} />
              <span>Textbook Distributions Progress Ledger</span>
            </h3>

            <div className="table-container" style={{ overflowX: 'auto', border: '1px solid var(--border-color)', borderRadius: '10px' }}>
              <table className="data-table">
                <thead>
                  <tr>
                    {textbookColumnsList.map(col => visibleTextbookCols[col.key] && (
                      <th key={col.key}>{col.label}</th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {textbookData.books.length === 0 ? (
                    <tr>
                      <td colSpan={Object.values(visibleTextbookCols).filter(Boolean).length} className="empty-state">
                        No textbooks distribution records or target school details match filters.
                      </td>
                    </tr>
                  ) : (
                    textbookData.books.map((book, idx) => {
                      const compPct = book.targetTotal > 0 ? Math.min(100, Math.round((book.availableTotal / book.targetTotal) * 100)) : 0;
                      return (
                        <tr key={idx}>
                          {visibleTextbookCols.code && <td><code>{book.code}</code></td>}
                          {visibleTextbookCols.name && <td><strong>{book.name}</strong></td>}
                          {visibleTextbookCols.syllabus && (
                            <td>
                              <span style={{ fontWeight: '600', color: book.syllabus === 'NCERT' ? 'var(--primary)' : 'var(--accent-teal)' }}>
                                {book.syllabus}
                              </span>
                            </td>
                          )}
                          {visibleTextbookCols.classId && <td>{book.classId}</td>}
                          {visibleTextbookCols.rate && <td style={{ fontWeight: '500' }}>{formatCurrency(book.rate || 0)}</td>}
                          {visibleTextbookCols.targetTotal && <td>{book.targetTotal}</td>}
                          {visibleTextbookCols.targetCost && <td style={{ color: 'var(--text-muted)' }}>{formatCurrency(book.targetCost || 0)}</td>}
                          {visibleTextbookCols.oldStock && <td>{book.oldStock}</td>}
                          {visibleTextbookCols.netRequirement && <td>{book.netRequirement}</td>}
                          {visibleTextbookCols.netRequirementCost && <td style={{ fontWeight: '600', color: 'var(--primary)' }}>{formatCurrency(book.netRequirementCost || 0)}</td>}
                          {visibleTextbookCols.distributedTotal && <td>{book.distributedTotal}</td>}
                          {visibleTextbookCols.distributedCost && <td style={{ color: 'var(--accent-teal)' }}>{formatCurrency(book.distributedCost || 0)}</td>}
                          {visibleTextbookCols.availableTotal && <td>{book.availableTotal}</td>}
                          {visibleTextbookCols.pendingTotal && (
                            <td style={{ color: book.pendingTotal > 0 ? 'var(--accent-rose)' : 'var(--accent-teal)', fontWeight: 'bold' }}>
                              {book.pendingTotal}
                            </td>
                          )}
                          {visibleTextbookCols.status && (
                            <td>
                              <span className={`badge ${compPct >= 100 ? 'badge-active' : 'badge-inactive'}`}>
                                {compPct}%
                              </span>
                            </td>
                          )}
                        </tr>
                      );
                    })
                  )}

                  {/* Totals row */}
                  {textbookData.books.length > 0 && (
                    <tr style={{ background: '#f8fafc', fontWeight: '800', borderTop: '2px solid var(--border-color)' }}>
                      {visibleTextbookCols.code && <td>TOTALS</td>}
                      {visibleTextbookCols.name && <td>-</td>}
                      {visibleTextbookCols.syllabus && <td>-</td>}
                      {visibleTextbookCols.classId && <td>-</td>}
                      {visibleTextbookCols.rate && <td>-</td>}
                      {visibleTextbookCols.targetTotal && <td>{textbookData.totalTarget.toLocaleString()}</td>}
                      {visibleTextbookCols.targetCost && <td style={{ color: 'var(--accent-rose)' }}>{formatCurrency(textbookData.totalTargetCost)}</td>}
                      {visibleTextbookCols.oldStock && <td>{textbookData.totalOldStock.toLocaleString()}</td>}
                      {visibleTextbookCols.netRequirement && <td>{textbookData.totalNetRequirement.toLocaleString()}</td>}
                      {visibleTextbookCols.netRequirementCost && <td style={{ color: 'var(--primary)' }}>{formatCurrency(textbookData.totalNetRequirementCost)}</td>}
                      {visibleTextbookCols.distributedTotal && <td>{textbookData.totalDistributed.toLocaleString()}</td>}
                      {visibleTextbookCols.distributedCost && <td style={{ color: 'var(--accent-teal)' }}>{formatCurrency(textbookData.totalDistributedCost)}</td>}
                      {visibleTextbookCols.availableTotal && <td>{textbookData.totalAvailable.toLocaleString()}</td>}
                      {visibleTextbookCols.pendingTotal && (
                        <td style={{ color: textbookData.totalPending > 0 ? 'var(--accent-rose)' : 'var(--accent-teal)' }}>
                          {textbookData.totalPending.toLocaleString()}
                        </td>
                      )}
                      {visibleTextbookCols.status && (
                        <td>
                          {textbookData.totalTarget > 0 ? Math.min(100, Math.round((textbookData.totalAvailable / textbookData.totalTarget) * 100)) : 0}%
                        </td>
                      )}
                    </tr>
                  )}
                </tbody>
              </table>
            </div>
          </div>
        )}

        {/* --- SUBREPORT TAB 3: NOTEBOOKS --- */}
        {activeTab !== 'matrix' && subReport === 'notebooks' && (
          <div>
            <h3 style={{ fontSize: '1.1rem', fontWeight: '700', marginBottom: '16px', display: 'flex', alignItems: 'center', gap: '8px' }}>
              <BookMarked size={18} style={{ color: 'var(--primary)' }} />
              <span>Notebook Distributions Progress Ledger</span>
            </h3>

            <div className="table-container" style={{ overflowX: 'auto', border: '1px solid var(--border-color)', borderRadius: '10px' }}>
              <table className="data-table">
                <thead>
                  <tr>
                    {notebookColumnsList.map(col => visibleNotebookCols[col.key] && (
                      <th key={col.key}>{col.label}</th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {notebookData.notebooks.length === 0 ? (
                    <tr>
                      <td colSpan={Object.values(visibleNotebookCols).filter(Boolean).length} className="empty-state">
                        No notebooks distribution records or target school details match filters.
                      </td>
                    </tr>
                  ) : (
                    notebookData.notebooks.map((book, idx) => {
                      const compPct = book.targetTotal > 0 ? Math.min(100, Math.round((book.availableTotal / book.targetTotal) * 100)) : 0;
                      return (
                        <tr key={idx}>
                          {visibleNotebookCols.name && <td><strong>{book.name}</strong></td>}
                          {visibleNotebookCols.cost && <td style={{ fontWeight: '500' }}>{formatCurrency(book.cost || 0)}</td>}
                          {visibleNotebookCols.targetTotal && <td>{book.targetTotal}</td>}
                          {visibleNotebookCols.targetCost && <td style={{ color: 'var(--text-muted)' }}>{formatCurrency(book.targetCost || 0)}</td>}
                          {visibleNotebookCols.oldStock && <td>{book.oldStock}</td>}
                          {visibleNotebookCols.netRequirement && <td>{book.netRequirement}</td>}
                          {visibleNotebookCols.netRequirementCost && <td style={{ fontWeight: '600', color: 'var(--primary)' }}>{formatCurrency(book.netRequirementCost || 0)}</td>}
                          {visibleNotebookCols.distributedTotal && <td>{book.distributedTotal}</td>}
                          {visibleNotebookCols.distributedCost && <td style={{ color: 'var(--accent-teal)' }}>{formatCurrency(book.distributedCost || 0)}</td>}
                          {visibleNotebookCols.availableTotal && <td>{book.availableTotal}</td>}
                          {visibleNotebookCols.pendingTotal && (
                            <td style={{ color: book.pendingTotal > 0 ? 'var(--accent-rose)' : 'var(--accent-teal)', fontWeight: 'bold' }}>
                              {book.pendingTotal}
                            </td>
                          )}
                          {visibleNotebookCols.status && (
                            <td>
                              <span className={`badge ${compPct >= 100 ? 'badge-active' : 'badge-inactive'}`}>
                                {compPct}%
                              </span>
                            </td>
                          )}
                        </tr>
                      );
                    })
                  )}

                  {/* Totals row */}
                  {notebookData.notebooks.length > 0 && (
                    <tr style={{ background: '#f8fafc', fontWeight: '800', borderTop: '2px solid var(--border-color)' }}>
                      {visibleNotebookCols.name && <td>TOTALS</td>}
                      {visibleNotebookCols.cost && <td>-</td>}
                      {visibleNotebookCols.targetTotal && <td>{notebookData.totalTarget.toLocaleString()}</td>}
                      {visibleNotebookCols.targetCost && <td style={{ color: 'var(--accent-rose)' }}>{formatCurrency(notebookData.totalTargetCost)}</td>}
                      {visibleNotebookCols.oldStock && <td>{notebookData.totalOldStock.toLocaleString()}</td>}
                      {visibleNotebookCols.netRequirement && <td>{notebookData.totalNetRequirement.toLocaleString()}</td>}
                      {visibleNotebookCols.netRequirementCost && <td style={{ color: 'var(--primary)' }}>{formatCurrency(notebookData.totalNetRequirementCost)}</td>}
                      {visibleNotebookCols.distributedTotal && <td>{notebookData.totalDistributed.toLocaleString()}</td>}
                      {visibleNotebookCols.distributedCost && <td style={{ color: 'var(--accent-teal)' }}>{formatCurrency(notebookData.totalDistributedCost)}</td>}
                      {visibleNotebookCols.availableTotal && <td>{notebookData.totalAvailable.toLocaleString()}</td>}
                      {visibleNotebookCols.pendingTotal && (
                        <td style={{ color: notebookData.totalPending > 0 ? 'var(--accent-rose)' : 'var(--accent-teal)' }}>
                          {notebookData.totalPending.toLocaleString()}
                        </td>
                      )}
                      {visibleNotebookCols.status && (
                        <td>
                          {notebookData.totalTarget > 0 ? Math.min(100, Math.round((notebookData.totalAvailable / notebookData.totalTarget) * 100)) : 0}%
                        </td>
                      )}
                    </tr>
                  )}
                </tbody>
              </table>
            </div>
          </div>
        )}

        {/* --- SUBREPORT TAB 4: CASTE-WISE --- */}
        {subReport === 'caste' && (
          <div>
            <h3 style={{ fontSize: '1.1rem', fontWeight: '700', marginBottom: '16px', display: 'flex', alignItems: 'center', gap: '8px' }}>
              <Users size={18} style={{ color: 'var(--accent-teal)' }} />
              <span>Caste-wise Enrollment & Distribution Breakdown</span>
            </h3>

            <div className="table-container" style={{ overflowX: 'auto', border: '1px solid var(--border-color)', borderRadius: '10px' }}>
              <table className="data-table">
                <thead>
                  <tr>
                    {casteColumnsList.map(col => visibleCasteCols[col.key] && (
                      <th key={col.key}>{col.label}</th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {casteData.rows.length === 0 ? (
                    <tr>
                      <td colSpan={Object.values(visibleCasteCols).filter(Boolean).length} className="empty-state">
                        No caste counts or school logs match filters.
                      </td>
                    </tr>
                  ) : (
                    casteData.rows.map((row, idx) => (
                      <tr key={idx}>
                        {visibleCasteCols.classId && <td><strong>{row.classId}</strong></td>}
                        {visibleCasteCols.casteName && <td><span style={{ background: '#f1f5f9', padding: '4px 8px', borderRadius: '6px', fontSize: '0.85rem', fontWeight: '600', color: 'var(--text-main)' }}>{row.casteName}</span></td>}
                        {visibleCasteCols.boys && <td style={{ color: '#2563eb' }}>{row.boys}</td>}
                        {visibleCasteCols.girls && <td style={{ color: '#db2777' }}>{row.girls}</td>}
                        {visibleCasteCols.total && <td><strong>{row.total}</strong></td>}
                        {visibleCasteCols.cloth && <td>{row.cloth.toFixed(2)} M</td>}
                        {visibleCasteCols.cost && <td style={{ fontWeight: '600', color: 'var(--primary)' }}>{formatCurrency(row.cost)}</td>}
                        {visibleCasteCols.bookTarget && <td>{row.bookTarget.toLocaleString()} copies</td>}
                      </tr>
                    ))
                  )}

                  {/* Totals row */}
                  {casteData.rows.length > 0 && (
                    <tr style={{ background: '#f8fafc', fontWeight: '800', borderTop: '2px solid var(--border-color)' }}>
                      {visibleCasteCols.classId && <td>TOTALS</td>}
                      {visibleCasteCols.casteName && <td>-</td>}
                      {visibleCasteCols.boys && <td style={{ color: '#2563eb' }}>{casteData.totalBoys}</td>}
                      {visibleCasteCols.girls && <td style={{ color: '#db2777' }}>{casteData.totalGirls}</td>}
                      {visibleCasteCols.total && <td>{casteData.totalStudents}</td>}
                      {visibleCasteCols.cloth && <td>{casteData.totalCloth.toFixed(2)} M</td>}
                      {visibleCasteCols.cost && <td style={{ color: '#0d9488', fontSize: '0.95rem' }}>{formatCurrency(casteData.totalCost)}</td>}
                      {visibleCasteCols.bookTarget && <td style={{ color: 'var(--primary)' }}>{casteData.totalBookTarget.toLocaleString()} copies</td>}
                    </tr>
                  )}
                </tbody>
              </table>
            </div>
          </div>
        )}

        {/* --- REQUIREMENT MATRIX COMPONENT --- */}
        {activeTab === 'matrix' && (
          <GovtAnnexureMatrix 
            defaultTab={
              subReport === 'uniform' ? 'cloth' : 
              subReport === 'textbooks' ? (textbookSyllabusFilter === 'NCERT' ? 'ncert' : 'samacheer') : 
              subReport === 'notebooks' ? 'notebook' : 'cloth'
            }
            hideTabs={true}
          />
        )}

        {/* --- SUBREPORT TAB 5: GOVT ANNEXURE --- */}
        {subReport === 'annexure' && (
          <div>
            <h3 style={{ fontSize: '1.1rem', fontWeight: '700', marginBottom: '16px', display: 'flex', alignItems: 'center', gap: '8px' }}>
              <FileText size={18} style={{ color: 'var(--primary)' }} />
              <span>Govt Annexure Generator</span>
            </h3>

            <div style={{ display: 'flex', gap: '10px', marginBottom: '16px' }}>
              <button 
                className={`btn ${annexureCategory === 'uniform' ? 'btn-primary' : 'btn-secondary'}`}
                onClick={() => setAnnexureCategory('uniform')}
              >
                Uniform
              </button>
              <button 
                className={`btn ${annexureCategory === 'textbook_ncert' ? 'btn-primary' : 'btn-secondary'}`}
                onClick={() => setAnnexureCategory('textbook_ncert')}
              >
                NCERT Textbooks
              </button>
              <button 
                className={`btn ${annexureCategory === 'textbook_samacheer' ? 'btn-primary' : 'btn-secondary'}`}
                onClick={() => setAnnexureCategory('textbook_samacheer')}
              >
                Samacheer Textbooks
              </button>
              <button 
                className={`btn ${annexureCategory === 'notebook' ? 'btn-primary' : 'btn-secondary'}`}
                onClick={() => setAnnexureCategory('notebook')}
              >
                Notebooks
              </button>
            </div>

            <div style={{ padding: '16px', background: '#f8fafc', border: '1px solid var(--border-color)', borderRadius: '8px', marginBottom: '24px' }}>
              <h4 style={{ fontSize: '0.95rem', fontWeight: '600', marginBottom: '12px' }}>Select Columns to Include:</h4>
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(200px, 1fr))', gap: '12px' }}>
                {annexureCategory === 'uniform' && uniformItems.map(item => (
                  <label key={item.id} style={{ display: 'flex', alignItems: 'center', gap: '8px', fontSize: '0.85rem' }}>
                    <input 
                      type="checkbox" 
                      checked={!!selectedAnnexureItems[item.id]} 
                      onChange={(e) => setSelectedAnnexureItems(prev => ({...prev, [item.id]: e.target.checked}))}
                    />
                    {item.name}
                  </label>
                ))}
                {annexureCategory === 'textbook_ncert' && textbooks.filter(t => t.syllabus === 'NCERT').map(item => (
                  <label key={item.id} style={{ display: 'flex', alignItems: 'center', gap: '8px', fontSize: '0.85rem' }}>
                    <input 
                      type="checkbox" 
                      checked={!!selectedAnnexureItems[item.id]} 
                      onChange={(e) => setSelectedAnnexureItems(prev => ({...prev, [item.id]: e.target.checked}))}
                    />
                    {item.name} (Class {item.classId})
                  </label>
                ))}
                {annexureCategory === 'textbook_samacheer' && textbooks.filter(t => t.syllabus === 'Samacheer').map(item => (
                  <label key={item.id} style={{ display: 'flex', alignItems: 'center', gap: '8px', fontSize: '0.85rem' }}>
                    <input 
                      type="checkbox" 
                      checked={!!selectedAnnexureItems[item.id]} 
                      onChange={(e) => setSelectedAnnexureItems(prev => ({...prev, [item.id]: e.target.checked}))}
                    />
                    {item.name} (Class {item.classId})
                  </label>
                ))}
                {annexureCategory === 'notebook' && notebookItems.map(item => (
                  <label key={item.id} style={{ display: 'flex', alignItems: 'center', gap: '8px', fontSize: '0.85rem' }}>
                    <input 
                      type="checkbox" 
                      checked={!!selectedAnnexureItems[item.id]} 
                      onChange={(e) => setSelectedAnnexureItems(prev => ({...prev, [item.id]: e.target.checked}))}
                    />
                    {item.name}
                  </label>
                ))}
              </div>
            </div>

            <div style={{ padding: '16px', background: '#fff', border: '1px solid var(--border-color)', borderRadius: '8px', marginBottom: '24px', overflowX: 'auto' }}>
              <h4 style={{ fontSize: '1.05rem', fontWeight: '700', marginBottom: '16px' }}>Annexure Live Preview</h4>
              {annexureTableData.rows.length === 0 ? (
                <div style={{ textAlign: 'center', padding: '24px', color: 'var(--text-light)' }}>
                  No data available for the current filters. Please adjust your selection or check materials.
                </div>
              ) : (
                <>
                  <table className="data-table" style={{ width: '100%', minWidth: '800px', marginBottom: '16px' }}>
                    <thead>
                      <tr>
                        {annexureTableData.columns.map((col, idx) => (
                          <th key={idx}>{col}</th>
                        ))}
                      </tr>
                    </thead>
                    <tbody>
                      {annexureTableData.rows
                        .slice((annexurePage - 1) * annexureItemsPerPage, annexurePage * annexureItemsPerPage)
                        .map((row, rIdx) => (
                          <tr key={rIdx}>
                            {row.map((cell, cIdx) => (
                              <td key={cIdx} style={{ fontWeight: cIdx < 2 ? '600' : 'normal', color: cIdx >= 2 && cell > 0 ? 'var(--primary)' : 'inherit' }}>
                                {cell}
                              </td>
                            ))}
                          </tr>
                        ))
                      }
                    </tbody>
                  </table>
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                    <span style={{ fontSize: '0.85rem', color: 'var(--text-light)' }}>
                      Showing {(annexurePage - 1) * annexureItemsPerPage + 1} to {Math.min(annexurePage * annexureItemsPerPage, annexureTableData.rows.length)} of {annexureTableData.rows.length} rows
                    </span>
                    <div style={{ display: 'flex', gap: '8px' }}>
                      <button 
                        className="btn btn-secondary" 
                        disabled={annexurePage === 1}
                        onClick={() => setAnnexurePage(p => p - 1)}
                        style={{ padding: '6px 12px', fontSize: '0.85rem' }}
                      >
                        Previous
                      </button>
                      <button 
                        className="btn btn-secondary" 
                        disabled={annexurePage * annexureItemsPerPage >= annexureTableData.rows.length}
                        onClick={() => setAnnexurePage(p => p + 1)}
                        style={{ padding: '6px 12px', fontSize: '0.85rem' }}
                      >
                        Next
                      </button>
                    </div>
                  </div>
                </>
              )}
            </div>

            <div style={{ display: 'flex', justifyContent: 'flex-start' }}>
              <button 
                className="btn btn-primary" 
                onClick={generateAnnexureExcel}
                style={{ display: 'flex', alignItems: 'center', gap: '8px', padding: '12px 24px', fontSize: '1rem' }}
              >
                <Download size={18} />
                Generate Annexure Excel (CSV)
              </button>
            </div>
          </div>
        )}

      </div>
    </div>
  );
};

export default Reports;
