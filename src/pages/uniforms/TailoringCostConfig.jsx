import React, { useContext, useState } from 'react';
import { AppContext } from '../../context/AppContext';
import { Coins, Search, Lock, Check, Settings } from 'lucide-react';
import ExcelImportExport from '../../components/ExcelImportExport';
import { api } from '../../services/endpoints';

const TailoringCostConfig = () => {
  const { tailoringCosts, uniformItems, updateTailoringCost, classLevels, genders, refreshData } = useContext(AppContext);

  // Search & Filters
  const [classFilter, setClassFilter] = useState('All');
  const [genderFilter, setGenderFilter] = useState('All');
  const [search, setSearch] = useState('');
  
  const [currentPage, setCurrentPage] = useState(1);
  const itemsPerPage = 10;

  // Track success indicators for inline inputs
  const [savedLogs, setSavedLogs] = useState({}); // { [id]: boolean }

  // Resolve item names
  const getItemName = (itemId) => {
    const item = uniformItems.find(i => i.id === itemId);
    return item ? item.name : 'Unknown Item';
  };

  // Filter costs
  const filteredCosts = tailoringCosts.filter(tc => {
    const itemName = getItemName(tc.itemId).toLowerCase();
    const matchesSearch = itemName.includes(search.toLowerCase());
    const matchesClass = classFilter === 'All' || tc.classId === classFilter;
    const matchesGender = genderFilter === 'All' || tc.gender === genderFilter;
    
    return matchesSearch && matchesClass && matchesGender;
  });

  // Handle direct cost change
  const handleCostChange = (classId, gender, itemId, costVal, tcId) => {
    const numericCost = parseFloat(costVal) || 0;
    updateTailoringCost(classId, gender, itemId, numericCost);

    // Show temporary saved checkmark
    setSavedLogs(prev => ({ ...prev, [tcId]: true }));
    setTimeout(() => {
      setSavedLogs(prev => ({ ...prev, [tcId]: false }));
    }, 1500);
  };

  // Pagination Math
  const totalItems = filteredCosts.length;
  const totalPages = Math.ceil(totalItems / itemsPerPage);
  const indexOfLastItem = currentPage * itemsPerPage;
  const indexOfFirstItem = indexOfLastItem - itemsPerPage;
  const currentItems = filteredCosts.slice(indexOfFirstItem, indexOfLastItem);

  const goToNextPage = () => {
    if (currentPage < totalPages) setCurrentPage(currentPage + 1);
  };
  
  const goToPrevPage = () => {
    if (currentPage > 1) setCurrentPage(currentPage - 1);
  };

  return (
    <div>
      <div className="page-header">
        <div className="page-title-group">
          <h1>Tailoring Cost Configuration</h1>
          <p>Predefine and manage standard tailoring stitching costs class-wise and gender-wise.</p>
        </div>
        <div style={{
          display: 'flex',
          alignItems: 'center',
          gap: '8px',
          padding: '8px 16px',
          backgroundColor: 'rgba(13, 148, 136, 0.08)',
          border: '1px solid rgba(13, 148, 136, 0.2)',
          borderRadius: '8px',
          color: 'var(--accent-teal)',
          fontSize: '0.85rem',
          fontWeight: '600'
        }}>
          <Lock size={14} /> Admin Mode Active
        </div>
      </div>

      {/* Excel Import/Export */}
      <ExcelImportExport
        moduleName="Tailoring Costs"
        onDownloadTemplate={api.downloadTailoringCostTemplate}
        onUpload={api.uploadTailoringCosts}
        onSuccess={refreshData}
      />

      {/* Controls panel */}
      <div className="controls-panel card" style={{ background: '#ffffff', borderRadius: '16px', border: '1px solid var(--border-color)', marginBottom: '24px', display: 'flex', flexDirection: 'column', overflow: 'visible' }}>
        <div style={{ padding: '16px 24px', borderBottom: '1px solid var(--border-color)', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <h4 style={{ fontSize: '1.05rem', fontWeight: '700', margin: 0, display: 'flex', alignItems: 'center', gap: '8px' }}>
            <Settings size={18} style={{ color: 'var(--text-muted)' }} />
            Tailoring Cost Filters
          </h4>
        </div>
        
        <div style={{ padding: '20px 24px', display: 'flex', flexWrap: 'wrap', gap: '16px' }}>
          <div className="search-input-wrapper">
            <Search className="search-icon" />
            <input 
              type="text" 
              placeholder="Search uniform item (e.g. Shirt)..." 
              className="form-control"
              value={search}
              onChange={(e) => { setSearch(e.target.value); setCurrentPage(1); }}
            />
          </div>
          
          <div className="filters-wrapper">
            {/* Class Filter */}
            <select 
              className="select-filter"
              value={classFilter}
              onChange={(e) => { setClassFilter(e.target.value); setCurrentPage(1); }}
            >
              <option value="All">All Classes</option>
              {classLevels.map(cls => (
                <option key={cls.id} value={cls.name}>{cls.name}</option>
              ))}
            </select>

            {/* Gender Filter */}
            <select 
              className="select-filter"
              value={genderFilter}
              onChange={(e) => { setGenderFilter(e.target.value); setCurrentPage(1); }}
            >
              <option value="All">All Genders</option>
              {genders.filter(g => g.name !== 'Both').map(g => (
                <option key={g.id} value={g.name}>{g.name} Only</option>
              ))}
            </select>
          </div>
        </div>
      </div>

      {/* Costs List */}
      <div className="card">
        <div className="table-container">
          <table className="data-table">
            <thead>
              <tr>
                <th>Class</th>
                <th>Gender Target</th>
                <th>Uniform Item</th>
                <th style={{ width: '180px' }}>Stitching Cost (₹)</th>
              </tr>
            </thead>
            <tbody>
              {currentItems.length === 0 ? (
                <tr>
                  <td colSpan="4">
                    <div className="empty-state">No configuration items matching current filters.</div>
                  </td>
                </tr>
              ) : (
                currentItems.map((tc) => (
                  <tr key={tc.id}>
                    <td><strong>{tc.classId}</strong></td>
                    <td>
                      <span style={{ 
                        color: tc.gender === 'Boys' ? '#2563eb' : '#db2777',
                        fontWeight: '600'
                      }}>
                        {tc.gender}
                      </span>
                    </td>
                    <td>{getItemName(tc.itemId)}</td>
                    <td>
                      <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
                        <span style={{ color: 'var(--text-muted)' }}>₹</span>
                        <input 
                          type="number" 
                          className="form-control"
                          style={{ 
                            padding: '6px 10px', 
                            fontSize: '0.85rem', 
                            maxWidth: '100px',
                            background: '#ffffff',
                            border: '1px solid var(--border-color)',
                            textAlign: 'right'
                          }}
                          min="0"
                          value={tc.cost}
                          onChange={(e) => handleCostChange(tc.classId, tc.gender, tc.itemId, e.target.value, tc.id)}
                        />
                        {savedLogs[tc.id] && (
                          <span style={{ color: 'var(--accent-teal)', display: 'inline-flex' }}>
                            <Check size={16} />
                          </span>
                        )}
                      </div>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>

        {/* Pagination controls */}
        {totalPages > 1 && (
          <div className="pagination">
            <span className="pagination-info">
              Showing {indexOfFirstItem + 1} to {Math.min(indexOfLastItem, totalItems)} of {totalItems} rates
            </span>
            <div className="pagination-btns">
              <button 
                className="btn btn-secondary" 
                onClick={goToPrevPage} 
                disabled={currentPage === 1}
              >
                Previous
              </button>
              <button 
                className="btn btn-secondary" 
                onClick={goToNextPage} 
                disabled={currentPage === totalPages}
              >
                Next
              </button>
            </div>
          </div>
        )}
      </div>
    </div>
  );
};

export default TailoringCostConfig;
