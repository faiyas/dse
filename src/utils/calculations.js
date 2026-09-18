/**
 * Core Calculations Engine for Uniform Distribution Management System
 */

// Helper to get configuration for a class & gender
export const getConfigForClassGender = (configs, classId, gender) => {
  return configs.find(c => c.classId === classId && c.gender === gender) || null;
};

// Helper to get tailoring cost rate
export const getTailoringCostRate = (costs, classId, gender, itemId) => {
  const tc = costs.find(c => c.classId === classId && c.gender === gender && c.itemId === itemId);
  return tc ? tc.cost : 0;
};

/**
 * Calculates student summaries and uniform requirement/cost details for a school
 */
export const calculateSchoolSummary = (school, studentCounts, configs, costs, uniformItems) => {
  const schoolCounts = studentCounts.filter(sc => sc.schoolId === school.id);
  
  let totalBoys = 0;
  let totalGirls = 0;
  
  // itemMap will store: { [itemId]: { name: string, meter: number, cost: number } }
  const itemMap = {};
  
  // Initialize items structure
  uniformItems.forEach(item => {
    itemMap[item.id] = {
      id: item.id,
      name: item.name,
      meter: 0,
      cost: 0
    };
  });

  schoolCounts.forEach(sc => {
    const { classId, boysCount, girlsCount } = sc;
    totalBoys += boysCount;
    totalGirls += girlsCount;

    // Boys calculation
    if (boysCount > 0) {
      const boysConfig = getConfigForClassGender(configs, classId, 'Boys');
      if (boysConfig && boysConfig.items) {
        boysConfig.items.forEach(cItem => {
          if (itemMap[cItem.itemId]) {
            const meterPerStudent = cItem.meter || 0;
            const costPerStudent = getTailoringCostRate(costs, classId, 'Boys', cItem.itemId);
            
            itemMap[cItem.itemId].meter += boysCount * meterPerStudent;
            itemMap[cItem.itemId].cost += boysCount * costPerStudent;
          }
        });
      }
    }

    // Girls calculation
    if (girlsCount > 0) {
      const girlsConfig = getConfigForClassGender(configs, classId, 'Girls');
      if (girlsConfig && girlsConfig.items) {
        girlsConfig.items.forEach(cItem => {
          if (itemMap[cItem.itemId]) {
            const meterPerStudent = cItem.meter || 0;
            const costPerStudent = getTailoringCostRate(costs, classId, 'Girls', cItem.itemId);
            
            itemMap[cItem.itemId].meter += girlsCount * meterPerStudent;
            itemMap[cItem.itemId].cost += girlsCount * costPerStudent;
          }
        });
      }
    }
  });

  let totalClothMeter = 0;
  let totalTailoringCost = 0;
  Object.values(itemMap).forEach(val => {
    totalClothMeter += val.meter;
    totalTailoringCost += val.cost;
  });

  return {
    schoolId: school.id,
    schoolName: school.name,
    schoolCode: school.code,
    boys: totalBoys,
    girls: totalGirls,
    students: totalBoys + totalGirls,
    itemBreakdown: itemMap,
    totalClothMeter,
    totalTailoringCost,
    totalProjectCost: totalTailoringCost // Since we only calculate tailoring cost and items requirements (cloth meter is calculated but not priced - project cost total is typically tailoring cost or tailoring cost + cloth cost if cloth has pricing, but the instructions define "Grand Total Project Cost" as Grand Total Cloth Requirement (just summary) and Grand Total Tailoring Cost (so cost total is tailoring cost)).
  };
};

/**
 * Aggregates school summaries for a Zone
 */
export const calculateZoneSummary = (zone, schools, studentCounts, configs, costs, uniformItems) => {
  const zoneSchools = schools.filter(s => s.zoneId === zone.id);
  
  let totalBoys = 0;
  let totalGirls = 0;
  let totalClothMeter = 0;
  let totalTailoringCost = 0;

  const itemMap = {};
  uniformItems.forEach(item => {
    itemMap[item.id] = { id: item.id, name: item.name, meter: 0, cost: 0 };
  });

  zoneSchools.forEach(school => {
    const schoolSummary = calculateSchoolSummary(school, studentCounts, configs, costs, uniformItems);
    totalBoys += schoolSummary.boys;
    totalGirls += schoolSummary.girls;
    totalClothMeter += schoolSummary.totalClothMeter;
    totalTailoringCost += schoolSummary.totalTailoringCost;

    Object.keys(schoolSummary.itemBreakdown).forEach(itemId => {
      if (itemMap[itemId]) {
        itemMap[itemId].meter += schoolSummary.itemBreakdown[itemId].meter;
        itemMap[itemId].cost += schoolSummary.itemBreakdown[itemId].cost;
      }
    });
  });

  return {
    zoneId: zone.id,
    zoneName: zone.name,
    zoneCode: zone.code,
    schoolCount: zoneSchools.length,
    boys: totalBoys,
    girls: totalGirls,
    students: totalBoys + totalGirls,
    itemBreakdown: itemMap,
    totalClothMeter,
    totalTailoringCost,
    totalProjectCost: totalTailoringCost
  };
};

/**
 * Aggregates zone summaries for a Region
 */
export const calculateRegionSummary = (region, zones, schools, studentCounts, configs, costs, uniformItems) => {
  const regionZones = zones.filter(z => z.regionId === region.id);
  const regionZoneIds = regionZones.map(z => z.id);
  const regionSchools = schools.filter(s => regionZoneIds.includes(s.zoneId));

  let totalBoys = 0;
  let totalGirls = 0;
  let totalClothMeter = 0;
  let totalTailoringCost = 0;

  const itemMap = {};
  uniformItems.forEach(item => {
    itemMap[item.id] = { id: item.id, name: item.name, meter: 0, cost: 0 };
  });

  regionZones.forEach(zone => {
    const zoneSummary = calculateZoneSummary(zone, schools, studentCounts, configs, costs, uniformItems);
    totalBoys += zoneSummary.boys;
    totalGirls += zoneSummary.girls;
    totalClothMeter += zoneSummary.totalClothMeter;
    totalTailoringCost += zoneSummary.totalTailoringCost;

    Object.keys(zoneSummary.itemBreakdown).forEach(itemId => {
      if (itemMap[itemId]) {
        itemMap[itemId].meter += zoneSummary.itemBreakdown[itemId].meter;
        itemMap[itemId].cost += zoneSummary.itemBreakdown[itemId].cost;
      }
    });
  });

  return {
    regionId: region.id,
    regionName: region.name,
    regionCode: region.code,
    zoneCount: regionZones.length,
    schoolCount: regionSchools.length,
    boys: totalBoys,
    girls: totalGirls,
    students: totalBoys + totalGirls,
    itemBreakdown: itemMap,
    totalClothMeter,
    totalTailoringCost,
    totalProjectCost: totalTailoringCost
  };
};

/**
 * Calculates overall aggregated summary
 */
export const calculateOverallSummary = (regions, zones, schools, studentCounts, configs, costs, uniformItems) => {
  let totalBoys = 0;
  let totalGirls = 0;
  let totalClothMeter = 0;
  let totalTailoringCost = 0;

  const itemMap = {};
  uniformItems.forEach(item => {
    itemMap[item.id] = { id: item.id, name: item.name, meter: 0, cost: 0 };
  });

  regions.forEach(region => {
    const regionSummary = calculateRegionSummary(region, zones, schools, studentCounts, configs, costs, uniformItems);
    totalBoys += regionSummary.boys;
    totalGirls += regionSummary.girls;
    totalClothMeter += regionSummary.totalClothMeter;
    totalTailoringCost += regionSummary.totalTailoringCost;

    Object.keys(regionSummary.itemBreakdown).forEach(itemId => {
      if (itemMap[itemId]) {
        itemMap[itemId].meter += regionSummary.itemBreakdown[itemId].meter;
        itemMap[itemId].cost += regionSummary.itemBreakdown[itemId].cost;
      }
    });
  });

  return {
    regionsCount: regions.length,
    zonesCount: zones.length,
    schoolsCount: schools.length,
    boys: totalBoys,
    girls: totalGirls,
    students: totalBoys + totalGirls,
    itemBreakdown: itemMap,
    totalClothMeter,
    totalTailoringCost,
    totalProjectCost: totalTailoringCost
  };
};

/**
 * Formats a number to currency string (INR)
 */
export const formatCurrency = (amount) => {
  return new Intl.NumberFormat('en-IN', {
    style: 'currency',
    currency: 'INR',
    maximumFractionDigits: 0
  }).format(amount);
};


/**
 * Calculates textbook requirements and distributions school-wise
 */
export const calculateSchoolTextbooks = (school, studentCounts, textbooks, distributions, casteCategories = []) => {
  const schoolCounts = studentCounts.filter(sc => sc.schoolId === school.id);
  const schoolDists = distributions.filter(d => d.schoolId === school.id);

  let totalTarget = 0;
  let totalOldStock = 0;
  let totalDistributed = 0;
  let totalScDistributed = 0;
  let totalOebcDistributed = 0;
  let totalAvailable = 0;
  let totalNetRequirement = 0;
  let totalPending = 0;
  
  let totalTargetCost = 0;
  let totalOldStockCost = 0;
  let totalDistributedCost = 0;
  let totalNetRequirementCost = 0;
  let totalPendingCost = 0;

  const booksReport = textbooks.map(tb => {
    const classCount = schoolCounts.find(sc => sc.classId === tb.classId) || {};
    let targetSc = 0;
    let targetOebc = 0;
    
    if (classCount && classCount.casteCounts) {
      Object.keys(classCount.casteCounts).forEach(casteId => {
        const casteName = casteCategories.find(c => c.id === parseInt(casteId))?.name?.toUpperCase() || '';
        const casteData = classCount.casteCounts[casteId];
        const casteTotal = (casteData.boysCount || 0) + (casteData.girlsCount || 0);
        if (casteName.includes('SC')) {
          targetSc += casteTotal;
        } else if (casteName.includes('OEBC')) {
          targetOebc += casteTotal;
        }
      });
    }

    const targetTotal = targetSc + targetOebc;

    const dist = schoolDists.find(d => d.textbookId === tb.id) || { scCount: 0, oebcCount: 0 };
    const oldStock = dist.oldStock || 0;
    const distributedSc = dist.scCount || 0;
    const distributedOebc = dist.oebcCount || 0;
    const distributedTotal = distributedSc + distributedOebc;
    const availableTotal = oldStock + distributedTotal;
    const netRequirement = Math.max(0, targetTotal - oldStock);

    const pendingTotal = Math.max(0, targetTotal - availableTotal);
    const pendingSc = Math.min(Math.max(0, targetSc - distributedSc), pendingTotal);
    const pendingOebc = Math.max(0, pendingTotal - pendingSc);

    const rate = parseFloat(tb.rate) || 0;
    const targetCost = targetTotal * rate;
    const oldStockCost = oldStock * rate;
    const distributedCost = distributedTotal * rate;
    const netRequirementCost = netRequirement * rate;
    const pendingCost = pendingTotal * rate;

    totalTarget += targetTotal;
    totalOldStock += oldStock;
    totalDistributed += distributedTotal;
    totalScDistributed += distributedSc;
    totalOebcDistributed += distributedOebc;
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
      name: tb.name,
      code: tb.code,
      syllabus: tb.syllabus,
      classId: tb.classId,
      subject: tb.subject,
      medium: tb.medium,
      targetSc,
      targetOebc,
      targetTotal,
      oldStock,
      distributedSc,
      distributedOebc,
      distributedTotal,
      availableTotal,
      netRequirement,
      pendingSc,
      pendingOebc,
      pendingTotal,
      rate,
      targetCost,
      oldStockCost,
      distributedCost,
      netRequirementCost,
      pendingCost
    };
  });

  return {
    schoolId: school.id,
    schoolName: school.name,
    schoolCode: school.code,
    books: booksReport,
    totalTarget,
    totalOldStock,
    totalDistributed,
    totalScDistributed,
    totalOebcDistributed,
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

/**
 * Aggregates textbook reports for a Zone
 */
export const calculateZoneTextbooks = (zone, schools, studentCounts, textbooks, distributions, casteCategories = []) => {
  const zoneSchools = schools.filter(s => s.zoneId === zone.id);
  
  let totalTarget = 0;
  let totalOldStock = 0;
  let totalDistributed = 0;
  let totalScDistributed = 0;
  let totalOebcDistributed = 0;
  let totalAvailable = 0;
  let totalNetRequirement = 0;
  let totalPending = 0;

  let totalTargetCost = 0;
  let totalOldStockCost = 0;
  let totalDistributedCost = 0;
  let totalNetRequirementCost = 0;
  let totalPendingCost = 0;

  const booksMap = {};
  textbooks.forEach(tb => {
    booksMap[tb.id] = {
      id: tb.id,
      name: tb.name,
      code: tb.code,
      syllabus: tb.syllabus,
      classId: tb.classId,
      subject: tb.subject,
      medium: tb.medium,
      targetSc: 0,
      targetOebc: 0,
      targetTotal: 0,
      oldStock: 0,
      distributedSc: 0,
      distributedOebc: 0,
      distributedTotal: 0,
      availableTotal: 0,
      netRequirement: 0,
      pendingSc: 0,
      pendingOebc: 0,
      pendingTotal: 0,
      rate: parseFloat(tb.rate) || 0,
      targetCost: 0,
      oldStockCost: 0,
      distributedCost: 0,
      netRequirementCost: 0,
      pendingCost: 0
    };
  });

  zoneSchools.forEach(school => {
    const sReport = calculateSchoolTextbooks(school, studentCounts, textbooks, distributions, casteCategories);
    totalTarget += sReport.totalTarget;
    totalOldStock += sReport.totalOldStock;
    totalDistributed += sReport.totalDistributed;
    totalScDistributed += sReport.totalScDistributed;
    totalOebcDistributed += sReport.totalOebcDistributed;
    totalAvailable += sReport.totalAvailable;
    totalNetRequirement += sReport.totalNetRequirement;
    totalPending += sReport.totalPending;

    totalTargetCost += sReport.totalTargetCost;
    totalOldStockCost += sReport.totalOldStockCost;
    totalDistributedCost += sReport.totalDistributedCost;
    totalNetRequirementCost += sReport.totalNetRequirementCost;
    totalPendingCost += sReport.totalPendingCost;

    sReport.books.forEach(b => {
      if (booksMap[b.id]) {
        booksMap[b.id].targetSc += b.targetSc;
        booksMap[b.id].targetOebc += b.targetOebc;
        booksMap[b.id].targetTotal += b.targetTotal;
        booksMap[b.id].oldStock += b.oldStock;
        booksMap[b.id].distributedSc += b.distributedSc;
        booksMap[b.id].distributedOebc += b.distributedOebc;
        booksMap[b.id].distributedTotal += b.distributedTotal;
        booksMap[b.id].availableTotal += b.availableTotal;
        booksMap[b.id].netRequirement += b.netRequirement;
        booksMap[b.id].pendingSc += b.pendingSc;
        booksMap[b.id].pendingOebc += b.pendingOebc;
        booksMap[b.id].pendingTotal += b.pendingTotal;

        booksMap[b.id].targetCost += b.targetCost;
        booksMap[b.id].oldStockCost += b.oldStockCost;
        booksMap[b.id].distributedCost += b.distributedCost;
        booksMap[b.id].netRequirementCost += b.netRequirementCost;
        booksMap[b.id].pendingCost += b.pendingCost;
      }
    });
  });

  return {
    zoneId: zone.id,
    zoneName: zone.name,
    zoneCode: zone.code,
    books: Object.values(booksMap),
    totalTarget,
    totalOldStock,
    totalDistributed,
    totalScDistributed,
    totalOebcDistributed,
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

/**
 * Aggregates textbook reports for a Region
 */
export const calculateRegionTextbooks = (region, zones, schools, studentCounts, textbooks, distributions, casteCategories = []) => {
  const regionZones = zones.filter(z => z.regionId === region.id);
  const regionZoneIds = regionZones.map(z => z.id);
  const regionSchools = schools.filter(s => regionZoneIds.includes(s.zoneId));

  let totalTarget = 0;
  let totalOldStock = 0;
  let totalDistributed = 0;
  let totalScDistributed = 0;
  let totalOebcDistributed = 0;
  let totalAvailable = 0;
  let totalNetRequirement = 0;
  let totalPending = 0;

  let totalTargetCost = 0;
  let totalOldStockCost = 0;
  let totalDistributedCost = 0;
  let totalNetRequirementCost = 0;
  let totalPendingCost = 0;

  const booksMap = {};
  textbooks.forEach(tb => {
    booksMap[tb.id] = {
      id: tb.id,
      name: tb.name,
      code: tb.code,
      syllabus: tb.syllabus,
      classId: tb.classId,
      subject: tb.subject,
      medium: tb.medium,
      targetSc: 0,
      targetOebc: 0,
      targetTotal: 0,
      oldStock: 0,
      distributedSc: 0,
      distributedOebc: 0,
      distributedTotal: 0,
      availableTotal: 0,
      netRequirement: 0,
      pendingSc: 0,
      pendingOebc: 0,
      pendingTotal: 0,
      rate: parseFloat(tb.rate) || 0,
      targetCost: 0,
      oldStockCost: 0,
      distributedCost: 0,
      netRequirementCost: 0,
      pendingCost: 0
    };
  });

  regionZones.forEach(zone => {
    const zReport = calculateZoneTextbooks(zone, schools, studentCounts, textbooks, distributions, casteCategories);
    totalTarget += zReport.totalTarget;
    totalOldStock += zReport.totalOldStock;
    totalDistributed += zReport.totalDistributed;
    totalScDistributed += zReport.totalScDistributed;
    totalOebcDistributed += zReport.totalOebcDistributed;
    totalAvailable += zReport.totalAvailable;
    totalNetRequirement += zReport.totalNetRequirement;
    totalPending += zReport.totalPending;

    totalTargetCost += zReport.totalTargetCost;
    totalOldStockCost += zReport.totalOldStockCost;
    totalDistributedCost += zReport.totalDistributedCost;
    totalNetRequirementCost += zReport.totalNetRequirementCost;
    totalPendingCost += zReport.totalPendingCost;

    zReport.books.forEach(b => {
      if (booksMap[b.id]) {
        booksMap[b.id].targetSc += b.targetSc;
        booksMap[b.id].targetOebc += b.targetOebc;
        booksMap[b.id].targetTotal += b.targetTotal;
        booksMap[b.id].oldStock += b.oldStock;
        booksMap[b.id].distributedSc += b.distributedSc;
        booksMap[b.id].distributedOebc += b.distributedOebc;
        booksMap[b.id].distributedTotal += b.distributedTotal;
        booksMap[b.id].availableTotal += b.availableTotal;
        booksMap[b.id].netRequirement += b.netRequirement;
        booksMap[b.id].pendingSc += b.pendingSc;
        booksMap[b.id].pendingOebc += b.pendingOebc;
        booksMap[b.id].pendingTotal += b.pendingTotal;

        booksMap[b.id].targetCost += b.targetCost;
        booksMap[b.id].oldStockCost += b.oldStockCost;
        booksMap[b.id].distributedCost += b.distributedCost;
        booksMap[b.id].netRequirementCost += b.netRequirementCost;
        booksMap[b.id].pendingCost += b.pendingCost;
      }
    });
  });

  return {
    regionId: region.id,
    regionName: region.name,
    regionCode: region.code,
    books: Object.values(booksMap),
    totalTarget,
    totalOldStock,
    totalDistributed,
    totalScDistributed,
    totalOebcDistributed,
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

/**
 * Aggregates overall textbook reports
 */
export const calculateOverallTextbooks = (regions, zones, schools, studentCounts, textbooks, distributions, casteCategories = []) => {
  let totalTarget = 0;
  let totalOldStock = 0;
  let totalDistributed = 0;
  let totalScDistributed = 0;
  let totalOebcDistributed = 0;
  let totalAvailable = 0;
  let totalNetRequirement = 0;
  let totalPending = 0;
  let totalStock = 0;
  
  let totalTargetCost = 0;
  let totalOldStockCost = 0;
  let totalDistributedCost = 0;
  let totalNetRequirementCost = 0;
  let totalPendingCost = 0;
  let totalStockCost = 0;

  // Sum up total central stock and stock cost
  textbooks.forEach(tb => {
    const stockVal = tb.totalStock || 0;
    const rateVal = parseFloat(tb.rate) || 0;
    totalStock += stockVal;
    totalStockCost += stockVal * rateVal;
  });

  const booksMap = {};
  textbooks.forEach(tb => {
    booksMap[tb.id] = {
      id: tb.id,
      name: tb.name,
      code: tb.code,
      syllabus: tb.syllabus,
      classId: tb.classId,
      subject: tb.subject,
      medium: tb.medium,
      targetSc: 0,
      targetOebc: 0,
      targetTotal: 0,
      oldStock: 0,
      distributedSc: 0,
      distributedOebc: 0,
      distributedTotal: 0,
      availableTotal: 0,
      netRequirement: 0,
      pendingSc: 0,
      pendingOebc: 0,
      pendingTotal: 0,
      rate: parseFloat(tb.rate) || 0,
      targetCost: 0,
      oldStockCost: 0,
      distributedCost: 0,
      netRequirementCost: 0,
      pendingCost: 0
    };
  });

  regions.forEach(region => {
    const rReport = calculateRegionTextbooks(region, zones, schools, studentCounts, textbooks, distributions, casteCategories);
    totalTarget += rReport.totalTarget;
    totalOldStock += rReport.totalOldStock;
    totalDistributed += rReport.totalDistributed;
    totalScDistributed += rReport.totalScDistributed;
    totalOebcDistributed += rReport.totalOebcDistributed;
    totalAvailable += rReport.totalAvailable;
    totalNetRequirement += rReport.totalNetRequirement;
    totalPending += rReport.totalPending;

    totalTargetCost += rReport.totalTargetCost;
    totalOldStockCost += rReport.totalOldStockCost;
    totalDistributedCost += rReport.totalDistributedCost;
    totalNetRequirementCost += rReport.totalNetRequirementCost;
    totalPendingCost += rReport.totalPendingCost;

    rReport.books.forEach(b => {
      if (booksMap[b.id]) {
        booksMap[b.id].targetSc += b.targetSc;
        booksMap[b.id].targetOebc += b.targetOebc;
        booksMap[b.id].targetTotal += b.targetTotal;
        booksMap[b.id].oldStock += b.oldStock;
        booksMap[b.id].distributedSc += b.distributedSc;
        booksMap[b.id].distributedOebc += b.distributedOebc;
        booksMap[b.id].distributedTotal += b.distributedTotal;
        booksMap[b.id].availableTotal += b.availableTotal;
        booksMap[b.id].netRequirement += b.netRequirement;
        booksMap[b.id].pendingSc += b.pendingSc;
        booksMap[b.id].pendingOebc += b.pendingOebc;
        booksMap[b.id].pendingTotal += b.pendingTotal;

        booksMap[b.id].targetCost += b.targetCost;
        booksMap[b.id].oldStockCost += b.oldStockCost;
        booksMap[b.id].distributedCost += b.distributedCost;
        booksMap[b.id].netRequirementCost += b.netRequirementCost;
        booksMap[b.id].pendingCost += b.pendingCost;
      }
    });
  });

  return {
    books: Object.values(booksMap),
    totalTarget,
    totalOldStock,
    totalDistributed,
    totalScDistributed,
    totalOebcDistributed,
    totalAvailable,
    totalNetRequirement,
    totalPending,
    totalStock,
    totalTargetCost,
    totalOldStockCost,
    totalDistributedCost,
    totalNetRequirementCost,
    totalPendingCost,
    totalStockCost
  };
};
