import React, { useContext, useMemo } from 'react';
import { Link } from 'react-router-dom';
import { AppContext } from '../context/AppContext';
import { BookMarked, Users, School, Settings, Package, TrendingUp, CheckCircle, AlertCircle, Map, Layers, Coins, Database } from 'lucide-react';

const formatCurrency = (amount) => {
  return new Intl.NumberFormat('en-IN', {
    style: 'currency',
    currency: 'INR',
    maximumFractionDigits: 0
  }).format(amount || 0);
};

const NotebookDashboard = ({ curriculum = 'NCERT' }) => {
  const {
    notebookItems, notebookConfigurations, notebookRequirements, notebookDistributions,
    schools, studentCounts, classLevels, regions, zones, schoolBenefitSettings,
    allocatedBudgets
  } = useContext(AppContext);

  const curriculumKey = curriculum === 'NCERT' ? 'NCERT' : 'SAMACHEER';
  const displayCurriculum = curriculum === 'NCERT' ? 'NCERT' : 'Samacheer Kalvi';
  const color = curriculum === 'NCERT' ? '#4f46e5' : '#0d9488';
  const lightBg = curriculum === 'NCERT' ? 'rgba(79,70,229,0.06)' : 'rgba(13,148,136,0.06)';
  const borderColor = curriculum === 'NCERT' ? 'rgba(79,70,229,0.2)' : 'rgba(13,148,136,0.2)';
  const iconBg = curriculum === 'NCERT' ? 'rgba(79,70,229,0.1)' : 'rgba(13,148,136,0.1)';

  // Calculate Data
  const { summary, regionDemand, topItems } = useMemo(() => {
    const eligibleSchoolIds = new Set(
      schoolBenefitSettings
        .filter(s => s.notebookEnabled && (curriculumKey === 'NCERT' ? s.ncertEnabled : s.samacheerEnabled))
        .map(s => s.schoolId)
    );

    const activeItems = (notebookItems || []).filter(i => i.status !== 'Inactive');
    const activeItemIds = new Set(activeItems.map(i => i.id));

    // Curriculum configs (for coverage)
    const curriculumConfigs = (notebookConfigurations || []).filter(c => c.curriculum?.toUpperCase() === curriculumKey);
    const maxPossibleConfigs = classLevels.length * 2;
    const configCoverage = maxPossibleConfigs > 0 ? Math.round((curriculumConfigs.length / maxPossibleConfigs) * 100) : 0;

    // Filter students
    const eligibleSchools = schools.filter(s => eligibleSchoolIds.has(s.id));
    const eligibleStudentCounts = (studentCounts || []).filter(sc => eligibleSchoolIds.has(sc.schoolId));
    const totalStudents = eligibleStudentCounts.reduce((sum, sc) => sum + (sc.boys || 0) + (sc.girls || 0), 0);

    // Requirements calculations
    let totalTarget = 0;
    let totalTargetCost = 0;
    let totalDistributed = 0;
    let totalDistributedCost = 0;
    let totalOldStock = 0;
    let totalOldStockCost = 0;

    // Filter requirements to eligible schools and active items
    const relevantReqs = (notebookRequirements || []).filter(r => eligibleSchoolIds.has(r.schoolId) && activeItemIds.has(r.notebookItemId));
    relevantReqs.forEach(req => {
      const item = notebookItems.find(i => i.id === req.notebookItemId);
      const itemCost = item ? parseFloat(item.cost || 0) : 0;
      
      const targetQty = req.requiredQuantity || 0;
      totalTarget += targetQty;
      totalTargetCost += targetQty * itemCost;
      
      const distQty = req.distributedQuantity || 0;
      totalDistributed += distQty;
      totalDistributedCost += distQty * itemCost;
    });

    // Old Stock calculation from Distributions
    (notebookDistributions || []).forEach(dist => {
      if (eligibleSchoolIds.has(dist.schoolId) && activeItemIds.has(dist.notebookItemId)) {
        const item = notebookItems.find(i => i.id === dist.notebookItemId);
        const itemCost = item ? parseFloat(item.cost || 0) : 0;
        
        const oldQty = dist.oldStock || dist.old_stock || 0;
        totalOldStock += oldQty;
        totalOldStockCost += oldQty * itemCost;
      }
    });

    const totalPending = Math.max(0, totalTarget - totalDistributed);
    const completionRate = totalTarget > 0 ? ((totalDistributed / totalTarget) * 100).toFixed(1) : '0.0';
    const totalPendingCost = Math.max(0, totalTargetCost - totalDistributedCost);
    const totalNetRequirementCost = Math.max(0, totalTargetCost - totalOldStockCost);

    // Top Distributed Items
    const itemDistributionMap = {};
    (notebookDistributions || []).forEach(dist => {
      if (eligibleSchoolIds.has(dist.schoolId) && activeItemIds.has(dist.notebookItemId)) {
        itemDistributionMap[dist.notebookItemId] = (itemDistributionMap[dist.notebookItemId] || 0) + (dist.distributedQuantity || 0);
      }
    });

    const topItemsData = Object.entries(itemDistributionMap)
      .map(([itemId, distQty]) => {
        const item = notebookItems.find(i => i.id === parseInt(itemId));
        return {
          id: itemId,
          name: item ? item.name : 'Unknown Item',
          distributedTotal: distQty
        };
      })
      .sort((a, b) => b.distributedTotal - a.distributedTotal)
      .slice(0, 5);

    // Region Demand
    const regionDemandMap = {};
    regions.forEach(r => regionDemandMap[r.id] = { id: r.id, name: r.name, target: 0, distributed: 0 });

    relevantReqs.forEach(req => {
      const school = schools.find(s => s.id === req.schoolId);
      if (school) {
        const zone = zones.find(z => z.id === school.zoneId);
        if (zone && regionDemandMap[zone.regionId]) {
          regionDemandMap[zone.regionId].target += (req.requiredQuantity || 0);
          regionDemandMap[zone.regionId].distributed += (req.distributedQuantity || 0);
        }
      }
    });

    const regionDemandData = Object.values(regionDemandMap).sort((a, b) => b.target - a.target);

    return {
      summary: {
        activeItemsCount: activeItems.length,
        eligibleSchoolsCount: eligibleSchools.length,
        totalStudents,
        configCoverage,
        totalTarget,
        totalTargetCost,
        totalDistributed,
        totalDistributedCost,
        totalOldStock,
        totalOldStockCost,
        totalPending,
        totalPendingCost,
        totalNetRequirementCost,
        completionRate
      },
      regionDemand: regionDemandData,
      topItems: topItemsData
    };
  }, [schoolBenefitSettings, curriculumKey, notebookItems, notebookConfigurations, classLevels, schools, studentCounts, notebookRequirements, notebookDistributions, regions, zones]);

  const maxRegionTarget = summary.regionDemand?.length > 0 ? Math.max(...summary.regionDemand.map(r => r.target), 1) : 1;
  const maxItemDistributed = topItems.length > 0 ? Math.max(...topItems.map(b => b.distributedTotal), 1) : 1;

  return (
    <div className="page-fade-in">
      <div className="page-header" style={{ marginBottom: '24px' }}>
        <div className="page-title-group">
          <h1 style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
            <BookMarked size={28} color={color} />
            {displayCurriculum} Notebook Dashboard
          </h1>
          <p>Real-time analytics for notebook requirement planning and distribution tracking.</p>
        </div>
      </div>

      {/* KPI Cards (Matches Textbook Layout) */}
      <div className="kpi-grid">
        <div className="kpi-card">
          <div>
            <div className="kpi-label">Catalog Types</div>
            <div className="kpi-val">{summary.activeItemsCount} Items</div>
            <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', marginTop: '4px' }}>
              Active notebook varieties
            </div>
          </div>
          <div className="kpi-icon-wrapper primary" style={{ color: color, background: lightBg }}>
            <Package size={24} />
          </div>
        </div>

        <div className="kpi-card">
          <div>
            <div className="kpi-label">Eligible Schools</div>
            <div className="kpi-val">{summary.eligibleSchoolsCount}</div>
            <div style={{ fontSize: '0.75rem', color: 'var(--primary)', fontWeight: '600', marginTop: '4px' }}>
              {summary.totalStudents.toLocaleString()} Students
            </div>
          </div>
          <div className="kpi-icon-wrapper primary" style={{ color: '#0d9488', background: 'rgba(13, 148, 136, 0.08)' }}>
            <School size={24} />
          </div>
        </div>

        <div className="kpi-card">
          <div>
            <div className="kpi-label">Config Coverage</div>
            <div className="kpi-val">{summary.configCoverage}%</div>
            <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', marginTop: '4px' }}>
              Class setups completed
            </div>
          </div>
          <div className="kpi-icon-wrapper primary" style={{ color: '#f59e0b', background: 'rgba(245, 158, 11, 0.08)' }}>
            <Settings size={24} />
          </div>
        </div>

        <div className="kpi-card">
          <div>
            <div className="kpi-label">Old Stock (Previous Year)</div>
            <div className="kpi-val">{summary.totalOldStock.toLocaleString()}</div>
            <div style={{ fontSize: '0.75rem', color: 'var(--primary)', fontWeight: '600', marginTop: '4px' }}>
              Value: {formatCurrency(summary.totalOldStockCost)}
            </div>
          </div>
          <div className="kpi-icon-wrapper primary" style={{ color: '#f59e0b', background: 'rgba(245, 158, 11, 0.08)' }}>
            <BookMarked size={24} />
          </div>
        </div>

        <div className="kpi-card">
          <div>
            <div className="kpi-label">Required Copies</div>
            <div className="kpi-val">{summary.totalTarget.toLocaleString()}</div>
            <div style={{ fontSize: '0.75rem', color: 'var(--accent-amber)', fontWeight: '600', marginTop: '4px' }}>
              Value: {formatCurrency(summary.totalTargetCost)}
            </div>
          </div>
          <div className="kpi-icon-wrapper amber" style={{ color: '#d97706', background: 'rgba(217, 119, 6, 0.08)' }}>
            <AlertCircle size={24} />
          </div>
        </div>

        <div className="kpi-card">
          <div>
            <div className="kpi-label">Distributed Copies</div>
            <div className="kpi-val">{summary.totalDistributed.toLocaleString()}</div>
            <div style={{ fontSize: '0.75rem', color: 'var(--accent-teal)', fontWeight: '600', marginTop: '4px' }}>
              Value: {formatCurrency(summary.totalDistributedCost)}
            </div>
          </div>
          <div className="kpi-icon-wrapper teal" style={{ color: '#10b981', background: 'rgba(16, 185, 129, 0.08)' }}>
            <CheckCircle size={24} />
          </div>
        </div>

        <div className="kpi-card">
          <div>
            <div className="kpi-label">Completion Progress</div>
            <div className="kpi-val" style={{ color: parseFloat(summary.completionRate) >= 90 ? '#10b981' : '#f59e0b' }}>{summary.completionRate}%</div>
            <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', marginTop: '4px' }}>
              Pending: {summary.totalPending.toLocaleString()} ({formatCurrency(summary.totalPendingCost)})
            </div>
          </div>
          <div className="kpi-icon-wrapper rose" style={{ color: '#e11d48', background: 'rgba(225, 29, 72, 0.08)' }}>
            <TrendingUp size={24} />
          </div>
        </div>

        <div className="kpi-card" style={{ gridColumn: 'span 2' }}>
          <div>
            <div className="kpi-label">Grand Total Required Cost</div>
            <div className="kpi-val" style={{ color: 'var(--accent-rose)', fontWeight: '800' }}>{formatCurrency(summary.totalTargetCost)}</div>
            <div style={{ fontSize: '0.8rem', color: 'var(--text-muted)', marginTop: '4px' }}>
              Roundoffed Cost: {formatCurrency(Math.round(summary.totalTargetCost))}
            </div>
          </div>
          <div className="kpi-icon-wrapper rose">
            <Coins size={24} />
          </div>
        </div>

        <div className="kpi-card" style={{ gridColumn: 'span 2' }}>
          <div>
            <div className="kpi-label">Net New Purchase Cost Needed</div>
            <div className="kpi-val" style={{ color: 'var(--primary)', fontWeight: '800' }}>{formatCurrency(summary.totalNetRequirementCost)}</div>
            <div style={{ fontSize: '0.8rem', color: 'var(--text-muted)', marginTop: '4px' }}>
              Roundoffed Cost: {formatCurrency(Math.round(summary.totalNetRequirementCost))}
            </div>
            <div style={{ fontSize: '0.75rem', color: 'var(--accent-teal)', marginTop: '4px', fontWeight: '500' }}>
              * Accounts for leftover old stock
            </div>
          </div>
          <div className="kpi-icon-wrapper primary" style={{ background: 'rgba(37, 99, 235, 0.08)' }}>
            <Coins size={24} />
          </div>
        </div>

        <div className="kpi-card" style={{ gridColumn: 'span 2' }}>
          <div>
            <div className="kpi-label">Allocated Budget</div>
            <div className="kpi-val" style={{ color: 'var(--primary)', fontWeight: '800' }}>
              {formatCurrency(curriculumKey === 'NCERT' ? (allocatedBudgets?.ncertNotes || 0) : (allocatedBudgets?.samacheerNotes || 0))}
            </div>
          </div>
          <div className="kpi-icon-wrapper primary">
            <Database size={24} />
          </div>
        </div>

        <div className="kpi-card" style={{ gridColumn: 'span 2' }}>
          <div>
            <div className="kpi-label">Remaining Balance</div>
            <div className="kpi-val" style={{ color: ((curriculumKey === 'NCERT' ? (allocatedBudgets?.ncertNotes || 0) : (allocatedBudgets?.samacheerNotes || 0)) - summary.totalNetRequirementCost) >= 0 ? '#10b981' : '#e11d48', fontWeight: '800' }}>
              {formatCurrency((curriculumKey === 'NCERT' ? (allocatedBudgets?.ncertNotes || 0) : (allocatedBudgets?.samacheerNotes || 0)) - summary.totalNetRequirementCost)}
            </div>
          </div>
          <div className="kpi-icon-wrapper teal" style={{ background: 'rgba(16, 185, 129, 0.1)', color: '#10b981' }}>
            <Coins size={24} />
          </div>
        </div>
      </div>

      {/* Visual Analytics Row */}
      <div className="chart-container-flex">
        {/* Region demand */}
        <div className="card">
          <h2 className="card-title"><Map size={18} /> Region-wise Notebook Demand</h2>
          <div className="bar-chart-custom">
            {regionDemand.length === 0 ? (
              <div className="empty-state">No notebook demand calculated yet</div>
            ) : (
              regionDemand.map(reg => {
                const maxVal = regionDemand.length > 0 ? Math.max(...regionDemand.map(r => r.target), 1) : 1;
                const widthPct = Math.min((reg.target / maxVal) * 100, 100);
                return (
                  <div key={reg.id || reg.name} className="bar-chart-row">
                    <div className="bar-chart-label" title={reg.name}>{reg.name}</div>
                    <div className="bar-chart-track">
                      <div className="bar-chart-fill" style={{ width: `${widthPct}%`, background: `linear-gradient(to right, ${color}, ${color}dd)` }}></div>
                    </div>
                    <div className="bar-chart-val">{reg.target.toLocaleString()}</div>
                  </div>
                );
              })
            )}
          </div>
        </div>

        {/* Top Distributed Items */}
        <div className="card">
          <h2 className="card-title"><Layers size={18} /> Top Distributed Notebooks</h2>
          <div className="bar-chart-custom">
            {topItems.length === 0 ? (
              <div className="empty-state">No items distributed yet</div>
            ) : (
              topItems.map(b => {
                const maxVal = topItems.length > 0 ? Math.max(...topItems.map(i => i.distributedTotal), 1) : 1;
                const widthPct = Math.min((b.distributedTotal / maxVal) * 100, 100);
                return (
                  <div key={b.id} className="bar-chart-row">
                    <div className="bar-chart-label" title={b.name} style={{ width: '220px', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{b.name}</div>
                    <div className="bar-chart-track">
                      <div className="bar-chart-fill" style={{ width: `${widthPct}%`, background: 'linear-gradient(to right, #fbbf24, #d97706)' }}></div>
                    </div>
                    <div className="bar-chart-val">{b.distributedTotal.toLocaleString()} copies</div>
                  </div>
                );
              })
            )}
          </div>
        </div>
      </div>

    </div>
  );
};

export default NotebookDashboard;
