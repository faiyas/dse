import React, { useContext, useState } from 'react';
import { AppContext } from '../../context/AppContext';
import { Search, Plus, Edit, Trash2, X, AlertTriangle, Settings } from 'lucide-react';
import ExcelImportExport from '../../components/ExcelImportExport';
import { api } from '../../services/endpoints';

const SchoolManagement = () => {
  const { 
    schools, zones, regions, classLevels, schoolBenefitSettings,
    addSchool, updateSchool, deleteSchool, updateSchoolBenefitSettings, refreshData 
  } = useContext(AppContext);

  // Search & Filter state
  const [search, setSearch] = useState('');
  const [regionFilter, setRegionFilter] = useState('All');
  const [zoneFilter, setZoneFilter] = useState('All');
  const [schoolTypeFilter, setSchoolTypeFilter] = useState('All');
  const [currentPage, setCurrentPage] = useState(1);
  const itemsPerPage = 10;

  // Modal state
  const [isModalOpen, setIsModalOpen] = useState(false);
  const [isDeleteConfirmOpen, setIsDeleteConfirmOpen] = useState(false);
  const [selectedSchool, setSelectedSchool] = useState(null);

  // Form fields
  const [name, setName] = useState('');
  const [code, setCode] = useState('');
  const [address, setAddress] = useState('');
  const [village, setVillage] = useState('');
  const [district, setDistrict] = useState('');
  const [contactPerson, setContactPerson] = useState('');
  const [mobileNumber, setMobileNumber] = useState('');
  const [zoneId, setZoneId] = useState('');
  const [schoolType, setSchoolType] = useState('GOVT');

  // Benefit settings fields
  const [uniformEnabled, setUniformEnabled] = useState(true);
  const [uniformLkg, setUniformLkg] = useState(true);
  const [uniformUkg, setUniformUkg] = useState(true);
  const [uniformRangeText, setUniformRangeText] = useState('1-12');
  
  const [ncertEnabled, setNcertEnabled] = useState(true);
  const [ncertLkg, setNcertLkg] = useState(true);
  const [ncertUkg, setNcertUkg] = useState(true);
  const [ncertRangeText, setNcertRangeText] = useState('1-7');
  
  const [samacheerEnabled, setSamacheerEnabled] = useState(false);
  const [samacheerLkg, setSamacheerLkg] = useState(false);
  const [samacheerUkg, setSamacheerUkg] = useState(false);
  const [samacheerRangeText, setSamacheerRangeText] = useState('8-12');
  
  const [notebookEnabled, setNotebookEnabled] = useState(true);
  const [notebookLkg, setNotebookLkg] = useState(true);
  const [notebookUkg, setNotebookUkg] = useState(true);
  const [notebookRangeText, setNotebookRangeText] = useState('1-12');

  // Errors state
  const [error, setError] = useState('');

  // Helper resolvers
  const getZoneDetails = (zId) => {
    const zone = zones.find(z => z.id === zId);
    if (!zone) return { name: 'Unknown Zone', regionName: 'Unknown Region' };
    const reg = regions.find(r => r.id === zone.regionId);
    return {
      name: zone.name,
      regionName: reg ? reg.name : 'Unknown Region'
    };
  };

  const sortedClasses = [...classLevels].sort((a, b) => a.order - b.order);

  const getOrder = (id) => classLevels.find(c => String(c.id) === String(id))?.order || null;
  const getIdFromOrder = (order) => classLevels.find(c => c.order === order)?.id || null;

  const parseRangeText = (text, hasLkg, hasUkg) => {
    let startOrder = null;
    let endOrder = null;

    if (hasLkg) startOrder = 1;
    else if (hasUkg) startOrder = 2;

    const trimmed = text.trim();
    if (trimmed) {
      let minVal = 99;
      let maxVal = -1;
      const parts = trimmed.split(/[,-]/);
      parts.forEach(p => {
        const num = parseInt(p.trim(), 10);
        if (!isNaN(num)) {
          if (num < minVal) minVal = num;
          if (num > maxVal) maxVal = num;
        }
      });
      if (maxVal !== -1) {
        const classStartOrder = minVal + 2;
        const classEndOrder = maxVal + 2;
        if (startOrder === null || classStartOrder < startOrder) startOrder = classStartOrder;
        if (endOrder === null || classEndOrder > endOrder) endOrder = classEndOrder;
      }
    }
    
    if (startOrder !== null && endOrder === null) {
      if (hasUkg) endOrder = 2;
      if (hasLkg && !hasUkg) endOrder = 1;
    }
    return { startClassId: getIdFromOrder(startOrder), endClassId: getIdFromOrder(endOrder), startOrder, endOrder };
  };

  const formatRangeText = (startId, endId) => {
    let startOrder = getOrder(startId);
    let endOrder = getOrder(endId);
    let hasLkg = false;
    let hasUkg = false;
    let text = '';

    if (startOrder !== null && endOrder !== null) {
      if (startOrder <= 1 && endOrder >= 1) hasLkg = true;
      if (startOrder <= 2 && endOrder >= 2) hasUkg = true;
      
      let classStart = Math.max(3, startOrder) - 2;
      let classEnd = endOrder - 2;
      
      if (classEnd >= 1 && classStart <= 12 && classStart <= classEnd) {
         if (classStart === classEnd) text = `${classStart}`;
         else text = `${classStart}-${classEnd}`;
      }
    }
    return { hasLkg, hasUkg, text };
  };

  // Open modals
  const openAddModal = () => {
    setSelectedSchool(null);
    setName('');
    setCode('');
    setAddress('');
    setVillage('');
    setDistrict('');
    setContactPerson('');
    setMobileNumber('');
    setZoneId(zones[0]?.id || '');
    setSchoolType('GOVT');
    
    setUniformEnabled(true);
    setUniformLkg(true); setUniformUkg(true); setUniformRangeText('1-12');
    setNcertEnabled(true);
    setNcertLkg(true); setNcertUkg(true); setNcertRangeText('1-7');
    setSamacheerEnabled(false);
    setSamacheerLkg(false); setSamacheerUkg(false); setSamacheerRangeText('8-12');
    setNotebookEnabled(true);
    setNotebookLkg(true); setNotebookUkg(true); setNotebookRangeText('1-12');
    setError('');
    setIsModalOpen(true);
  };

  const openEditModal = (school) => {
    setSelectedSchool(school);
    setName(school.name);
    setCode(school.code);
    setAddress(school.address || '');
    setVillage(school.village || '');
    setDistrict(school.district || '');
    setContactPerson(school.contactPerson || '');
    setMobileNumber(school.mobileNumber || '');
    setZoneId(school.zoneId);
    setSchoolType(school.schoolType || 'GOVT');

    // Load benefit settings
    const settings = schoolBenefitSettings.find(s => s.schoolId === school.id) || {};
    
    setUniformEnabled(settings.uniformEnabled !== false);
    const uni = formatRangeText(settings.uniformStartClassId, settings.uniformEndClassId);
    setUniformLkg(uni.hasLkg); setUniformUkg(uni.hasUkg); setUniformRangeText(uni.text || '');

    setNcertEnabled(settings.ncertEnabled !== false);
    const nce = formatRangeText(settings.ncertStartClassId, settings.ncertEndClassId);
    setNcertLkg(nce.hasLkg); setNcertUkg(nce.hasUkg); setNcertRangeText(nce.text || '');

    setSamacheerEnabled(!!settings.samacheerEnabled);
    const sam = formatRangeText(settings.samacheerStartClassId, settings.samacheerEndClassId);
    setSamacheerLkg(sam.hasLkg); setSamacheerUkg(sam.hasUkg); setSamacheerRangeText(sam.text || '');

    setNotebookEnabled(settings.notebookEnabled !== false);
    const not = formatRangeText(settings.notebookStartClassId, settings.notebookEndClassId);
    setNotebookLkg(not.hasLkg); setNotebookUkg(not.hasUkg); setNotebookRangeText(not.text || '');

    setError('');
    setIsModalOpen(true);
  };

  // Save school handler
  const handleSave = async (e) => {
    e.preventDefault();
    if (!name.trim() || !code.trim() || !zoneId) {
      setError('School Name, School Code, and Assigned Zone are required.');
      return;
    }

    // Check code uniqueness
    const duplicate = schools.find(
      s => s.code.toLowerCase() === code.trim().toLowerCase() && 
      (!selectedSchool || s.id !== selectedSchool.id)
    );
    if (duplicate) {
      setError('School Code must be unique.');
      return;
    }

    const parsedNcert = parseRangeText(ncertRangeText, ncertLkg, ncertUkg);
    const parsedSam = parseRangeText(samacheerRangeText, samacheerLkg, samacheerUkg);

    // Validate mutually exclusive curriculum ranges
    if (ncertEnabled && samacheerEnabled) {
      const ncertStart = parsedNcert.startOrder || 1;
      const ncertEnd = parsedNcert.endOrder || 14;
      const samStart = parsedSam.startOrder || 1;
      const samEnd = parsedSam.endOrder || 14;
      
      if (ncertStart <= samEnd && ncertEnd >= samStart) {
        setError('NCERT and Samacheer cannot be enabled for the same classes. Please adjust the class ranges so they do not overlap.');
        return;
      }
    }

    const payload = {
      name: name.trim(),
      code: code.trim().toUpperCase(),
      schoolType,
      address: address.trim(),
      village: village.trim(),
      district: district.trim(),
      contactPerson: contactPerson.trim(),
      mobileNumber: mobileNumber.trim(),
      zoneId
    };

    try {
      let schoolId;
      if (selectedSchool) {
        schoolId = selectedSchool.id;
        await updateSchool({ ...payload, id: schoolId });
      } else {
        const newSchool = await addSchool(payload);
        schoolId = newSchool?.id;
      }

      // Sync settings
      if (schoolId) {
        const latestSettings = await api.fetchSchoolBenefitSettings();
        const settingsObj = latestSettings.find(s => s.schoolId === schoolId);
        if (settingsObj) {
          const parsedUni = parseRangeText(uniformRangeText, uniformLkg, uniformUkg);
          const parsedNot = parseRangeText(notebookRangeText, notebookLkg, notebookUkg);

          const settingsPayload = {
            schoolId,
            uniformEnabled,
            textbookEnabled: true,
            notebookEnabled,
            notebookStartClassId: parsedNot.startClassId,
            notebookEndClassId: parsedNot.endClassId,
            ncertEnabled,
            ncertStartClassId: parsedNcert.startClassId,
            ncertEndClassId: parsedNcert.endClassId,
            samacheerEnabled,
            samacheerStartClassId: parsedSam.startClassId,
            samacheerEndClassId: parsedSam.endClassId,
            uniformStartClassId: parsedUni.startClassId,
            uniformEndClassId: parsedUni.endClassId,
          };
          await updateSchoolBenefitSettings(settingsObj.id, settingsPayload);
        }
      }
      setIsModalOpen(false);
      await refreshData();
    } catch (err) {
      setError(err.message || 'An error occurred while saving.');
    }
  };

  // Delete handlers
  const openDeleteConfirm = (school) => {
    setSelectedSchool(school);
    setIsDeleteConfirmOpen(true);
  };

  const handleDelete = () => {
    if (selectedSchool) {
      deleteSchool(selectedSchool.id);
      setIsDeleteConfirmOpen(false);
      setSelectedSchool(null);
    }
  };

  // Filter school logic
  const filteredSchools = schools.filter(s => {
    const zoneDetails = getZoneDetails(s.zoneId);
    
    // Search filter
    const matchesSearch = s.name.toLowerCase().includes(search.toLowerCase()) || 
                          s.code.toLowerCase().includes(search.toLowerCase()) ||
                          (s.village && s.village.toLowerCase().includes(search.toLowerCase())) ||
                          (s.district && s.district.toLowerCase().includes(search.toLowerCase()));
    
    // Zonal / Regional filter
    const zoneObj = zones.find(z => z.id === s.zoneId);
    
    const matchesRegion = regionFilter === 'All' || (zoneObj && String(zoneObj.regionId) === String(regionFilter));
    const matchesZone = zoneFilter === 'All' || String(s.zoneId) === String(zoneFilter);
    const matchesType = schoolTypeFilter === 'All' || s.schoolType === schoolTypeFilter;

    return matchesSearch && matchesRegion && matchesZone && matchesType;
  });

  // Filtered zones for search filters
  const availableZonesForFilter = regionFilter === 'All' 
    ? zones 
    : zones.filter(z => String(z.regionId) === String(regionFilter));

  // Pagination Math
  const totalItems = filteredSchools.length;
  const totalPages = Math.ceil(totalItems / itemsPerPage);
  const indexOfLastItem = currentPage * itemsPerPage;
  const indexOfFirstItem = indexOfLastItem - itemsPerPage;
  const currentItems = filteredSchools.slice(indexOfFirstItem, indexOfLastItem);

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
          <h1>School Management</h1>
          <p>Register local schools, map their locations, and associate primary points of contact.</p>
        </div>
        <button 
          className="btn btn-primary" 
          onClick={openAddModal}
          disabled={zones.length === 0}
        >
          <Plus size={18} /> Add School
        </button>
      </div>

      {zones.length === 0 && (
        <div className="alert alert-danger">
          <span>You must create at least one <strong>Zone</strong> before adding a School.</span>
        </div>
      )}

      {/* Excel Import/Export */}
      <ExcelImportExport
        moduleName="Schools"
        onDownloadTemplate={api.downloadSchoolTemplate}
        onUpload={api.uploadSchools}
        onSuccess={refreshData}
      />

      {/* Controls panel */}
      <div className="controls-panel card" style={{ background: '#ffffff', borderRadius: '16px', border: '1px solid var(--border-color)', marginBottom: '24px', display: 'flex', flexDirection: 'column', overflow: 'visible' }}>
        <div style={{ padding: '16px 24px', borderBottom: '1px solid var(--border-color)', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <h4 style={{ fontSize: '1.05rem', fontWeight: '700', margin: 0, display: 'flex', alignItems: 'center', gap: '8px' }}>
            <Settings size={18} style={{ color: 'var(--text-muted)' }} />
            School Directory Filters
          </h4>
        </div>
        
        <div style={{ padding: '20px 24px', display: 'flex', flexWrap: 'wrap', gap: '16px' }}>
          <div className="search-input-wrapper">
            <Search className="search-icon" />
            <input 
              type="text" 
              placeholder="Search by name, code, village, district..." 
              className="form-control"
              value={search}
              onChange={(e) => { setSearch(e.target.value); setCurrentPage(1); }}
            />
          </div>
          
          <div className="filters-wrapper">
            {/* Region filter */}
            <select 
              className="select-filter"
              value={regionFilter}
              onChange={(e) => { 
                setRegionFilter(e.target.value); 
                setZoneFilter('All');
                setCurrentPage(1); 
              }}
            >
              <option value="All">All Regions</option>
              {regions.map(r => (
                <option key={r.id} value={r.id}>{r.name}</option>
              ))}
            </select>

            {/* Zone filter */}
            <select 
              className="select-filter"
              value={zoneFilter}
              onChange={(e) => { setZoneFilter(e.target.value); setCurrentPage(1); }}
            >
              <option value="All">All Zones</option>
              {availableZonesForFilter.map(z => (
                <option key={z.id} value={z.id}>{z.name}</option>
              ))}
            </select>

            {/* Type filter */}
            <select 
              className="select-filter"
              value={schoolTypeFilter}
              onChange={(e) => { setSchoolTypeFilter(e.target.value); setCurrentPage(1); }}
            >
              <option value="All">All School Types</option>
              <option value="GOVT">Government</option>
              <option value="AIDED">Government Aided</option>
            </select>
          </div>
        </div>
      </div>

      {/* Listing Grid */}
      <div className="card">
        <div className="table-container">
          <table className="data-table">
            <thead>
              <tr>
                <th>School Code</th>
                <th>School Name</th>
                <th>Type</th>
                <th>Region / Zone</th>
                <th>Enabled Benefits</th>
                <th>Village & District</th>
                <th>Contact</th>
                <th style={{ width: '100px' }}>Actions</th>
              </tr>
            </thead>
            <tbody>
              {currentItems.length === 0 ? (
                <tr>
                  <td colSpan="8">
                    <div className="empty-state">No schools found.</div>
                  </td>
                </tr>
              ) : (
                currentItems.map((school) => {
                  const zDetails = getZoneDetails(school.zoneId);
                  const sBenefits = schoolBenefitSettings.find(sb => sb.schoolId === school.id) || {};
                  return (
                    <tr key={school.id}>
                      <td><strong>{school.code}</strong></td>
                      <td>
                        <div>{school.name}</div>
                        <div style={{ fontSize: '0.8rem', color: 'var(--text-muted)' }}>{school.address}</div>
                      </td>
                      <td>
                        <span className={`badge ${school.schoolType === 'AIDED' ? 'badge-info' : 'badge-primary'}`} style={{
                          backgroundColor: school.schoolType === 'AIDED' ? '#e0f2fe' : '#f1f5f9',
                          color: school.schoolType === 'AIDED' ? '#0369a1' : '#475569',
                          padding: '4px 8px',
                          borderRadius: '4px',
                          fontWeight: '600',
                          fontSize: '0.75rem'
                        }}>
                          {school.schoolType === 'AIDED' ? 'Aided' : 'Govt'}
                        </span>
                      </td>
                      <td>
                        <div>{zDetails.name}</div>
                        <div style={{ fontSize: '0.8rem', color: 'var(--text-muted)' }}>{zDetails.regionName}</div>
                      </td>
                      <td>
                        <div style={{ display: 'flex', gap: '4px', flexWrap: 'wrap' }}>
                          {sBenefits.uniformEnabled && (
                            <span style={{ fontSize: '0.7rem', padding: '2px 6px', background: '#ecfdf5', color: '#047857', border: '1px solid #a7f3d0', borderRadius: '4px', fontWeight: '500' }}>Uniform</span>
                          )}
                          {sBenefits.ncertEnabled && (
                            <span style={{ fontSize: '0.7rem', padding: '2px 6px', background: '#eff6ff', color: '#1d4ed8', border: '1px solid #bfdbfe', borderRadius: '4px', fontWeight: '500' }}>NCERT</span>
                          )}
                          {sBenefits.samacheerEnabled && (
                            <span style={{ fontSize: '0.7rem', padding: '2px 6px', background: '#fdf2f8', color: '#be185d', border: '1px solid #fbcfe8', borderRadius: '4px', fontWeight: '500' }}>Samacheer</span>
                          )}
                        </div>
                      </td>
                      <td>{school.village || '-'}, {school.district || '-'}</td>
                      <td>
                        <div>{school.contactPerson || '-'}</div>
                        <div style={{ fontSize: '0.8rem', color: 'var(--text-muted)' }}>{school.mobileNumber}</div>
                      </td>
                      <td>
                        <div className="actions-cell">
                          <button className="btn-action edit" title="Edit" onClick={() => openEditModal(school)}>
                            <Edit size={16} />
                          </button>
                          <button className="btn-action delete" title="Delete" onClick={() => openDeleteConfirm(school)}>
                            <Trash2 size={16} />
                          </button>
                        </div>
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>

        {/* Pagination controls */}
        {totalPages > 1 && (
          <div className="pagination">
            <span className="pagination-info">
              Showing {indexOfFirstItem + 1} to {Math.min(indexOfLastItem, totalItems)} of {totalItems} schools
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

      {/* Save Modal */}
      {isModalOpen && (
        <div className="modal-overlay">
          <div className="modal-content" style={{ maxWidth: '600px' }}>
            <div className="modal-header">
              <h2 className="modal-title">{selectedSchool ? 'Edit School' : 'Add School'}</h2>
              <button className="modal-close" onClick={() => setIsModalOpen(false)}>
                <X size={20} />
              </button>
            </div>
            <form onSubmit={handleSave}>
              <div className="modal-body" style={{ maxHeight: '70vh', overflowY: 'auto' }}>
                {error && (
                  <div className="alert alert-danger">
                    <span>{error}</span>
                  </div>
                )}
                
                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '16px' }}>
                  <div className="form-group">
                    <label className="form-label">School Code *</label>
                    <input 
                      type="text" 
                      className="form-control" 
                      placeholder="e.g. SCH-102"
                      value={code}
                      onChange={(e) => setCode(e.target.value)}
                      required
                    />
                  </div>
                  <div className="form-group">
                    <label className="form-label">School Type *</label>
                    <select 
                      className="form-control"
                      value={schoolType}
                      onChange={(e) => {
                        const val = e.target.value;
                        setSchoolType(val);
                        if (val === 'GOVT') {
                          setNcertEnabled(true);
                          setSamacheerEnabled(false);
                        } else {
                          setNcertEnabled(false);
                          setSamacheerEnabled(true);
                        }
                      }}
                      required
                    >
                      <option value="GOVT">Government</option>
                      <option value="AIDED">Government Aided</option>
                    </select>
                  </div>
                </div>

                <div className="form-group">
                  <label className="form-label">School Name *</label>
                  <input 
                    type="text" 
                    className="form-control" 
                    placeholder="e.g. Alpha Model School"
                    value={name}
                    onChange={(e) => setName(e.target.value)}
                    required
                  />
                </div>

                <div className="form-group">
                  <label className="form-label">Assigned Zone *</label>
                  <select 
                    className="form-control"
                    value={zoneId}
                    onChange={(e) => setZoneId(e.target.value)}
                    required
                  >
                    {zones.map(z => {
                      const reg = regions.find(r => r.id === z.regionId);
                      return (
                        <option key={z.id} value={z.id}>
                          {z.name} ({reg ? reg.name : 'Unknown Region'})
                        </option>
                      );
                    })}
                  </select>
                </div>

                <div className="form-group">
                  <label className="form-label">Address</label>
                  <input 
                    type="text" 
                    className="form-control" 
                    placeholder="e.g. 123 Education Circle"
                    value={address}
                    onChange={(e) => setAddress(e.target.value)}
                  />
                </div>

                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '16px' }}>
                  <div className="form-group">
                    <label className="form-label">Village</label>
                    <input 
                      type="text" 
                      className="form-control" 
                      placeholder="e.g. Sector 15"
                      value={village}
                      onChange={(e) => setVillage(e.target.value)}
                    />
                  </div>
                  <div className="form-group">
                    <label className="form-label">District</label>
                    <input 
                      type="text" 
                      className="form-control" 
                      placeholder="e.g. Gurugram"
                      value={district}
                      onChange={(e) => setDistrict(e.target.value)}
                    />
                  </div>
                </div>

                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '16px' }}>
                  <div className="form-group">
                    <label className="form-label">Contact Person</label>
                    <input 
                      type="text" 
                      className="form-control" 
                      placeholder="e.g. Principal Jane"
                      value={contactPerson}
                      onChange={(e) => setContactPerson(e.target.value)}
                    />
                  </div>
                  <div className="form-group">
                    <label className="form-label">Mobile Number</label>
                    <input 
                      type="tel" 
                      className="form-control" 
                      placeholder="e.g. 9876543210"
                      value={mobileNumber}
                      onChange={(e) => setMobileNumber(e.target.value)}
                    />
                  </div>
                </div>

                {/* School Type & Benefits Configuration Section */}
                <div style={{ borderTop: '1px solid var(--border-color)', marginTop: '20px', paddingTop: '16px' }}>
                  <h3 style={{ fontSize: '0.95rem', fontWeight: '600', color: 'var(--text-color)', marginBottom: '14px' }}>Benefits & Curriculum Ranges</h3>
                  
                  {/* Uniform Checkbox & Ranges */}
                  <div style={{ background: '#f8fafc', padding: '12px', borderRadius: '6px', marginBottom: '12px', border: '1px solid #e2e8f0' }}>
                    <label style={{ display: 'flex', alignItems: 'center', gap: '8px', fontWeight: '600', cursor: 'pointer', margin: 0, fontSize: '0.85rem' }}>
                      <input 
                        type="checkbox" 
                        checked={uniformEnabled} 
                        onChange={(e) => setUniformEnabled(e.target.checked)} 
                      />
                      Uniform Benefit Enabled
                    </label>
                    
                    {uniformEnabled && (
                      <div style={{ display: 'flex', gap: '16px', marginTop: '10px', alignItems: 'center', flexWrap: 'wrap' }}>
                        <label style={{ display: 'flex', alignItems: 'center', gap: '4px', fontSize: '0.8rem', margin: 0, cursor: 'pointer' }}>
                          <input type="checkbox" checked={uniformLkg} onChange={e => setUniformLkg(e.target.checked)} /> LKG
                        </label>
                        <label style={{ display: 'flex', alignItems: 'center', gap: '4px', fontSize: '0.8rem', margin: 0, cursor: 'pointer' }}>
                          <input type="checkbox" checked={uniformUkg} onChange={e => setUniformUkg(e.target.checked)} /> UKG
                        </label>
                        <div style={{ display: 'flex', alignItems: 'center', gap: '8px', flex: 1, minWidth: '150px' }}>
                          <span style={{ fontSize: '0.8rem', whiteSpace: 'nowrap' }}>Classes:</span>
                          <input 
                            type="text" 
                            className="form-control" 
                            style={{ padding: '4px 8px', height: 'auto', fontSize: '0.8rem' }}
                            placeholder="e.g. 1-12"
                            value={uniformRangeText} 
                            onChange={(e) => setUniformRangeText(e.target.value)}
                          />
                        </div>
                      </div>
                    )}
                  </div>

                  {/* NCERT Checkbox & Ranges */}
                  <div style={{ background: '#f8fafc', padding: '12px', borderRadius: '6px', marginBottom: '12px', border: '1px solid #e2e8f0' }}>
                    <label style={{ display: 'flex', alignItems: 'center', gap: '8px', fontWeight: '600', cursor: 'pointer', margin: 0, fontSize: '0.85rem' }}>
                      <input 
                        type="checkbox" 
                        checked={ncertEnabled} 
                        onChange={(e) => setNcertEnabled(e.target.checked)} 
                      />
                      NCERT Textbooks Enabled
                    </label>
                    
                    {ncertEnabled && (
                      <div style={{ display: 'flex', gap: '16px', marginTop: '10px', alignItems: 'center', flexWrap: 'wrap' }}>
                        <label style={{ display: 'flex', alignItems: 'center', gap: '4px', fontSize: '0.8rem', margin: 0, cursor: 'pointer' }}>
                          <input type="checkbox" checked={ncertLkg} onChange={e => setNcertLkg(e.target.checked)} /> LKG
                        </label>
                        <label style={{ display: 'flex', alignItems: 'center', gap: '4px', fontSize: '0.8rem', margin: 0, cursor: 'pointer' }}>
                          <input type="checkbox" checked={ncertUkg} onChange={e => setNcertUkg(e.target.checked)} /> UKG
                        </label>
                        <div style={{ display: 'flex', alignItems: 'center', gap: '8px', flex: 1, minWidth: '150px' }}>
                          <span style={{ fontSize: '0.8rem', whiteSpace: 'nowrap' }}>Classes:</span>
                          <input 
                            type="text" 
                            className="form-control" 
                            style={{ padding: '4px 8px', height: 'auto', fontSize: '0.8rem' }}
                            placeholder="e.g. 1-7"
                            value={ncertRangeText} 
                            onChange={(e) => setNcertRangeText(e.target.value)}
                          />
                        </div>
                      </div>
                    )}
                  </div>

                  {/* Samacheer Checkbox & Ranges */}
                  <div style={{ background: '#f8fafc', padding: '12px', borderRadius: '6px', marginBottom: '12px', border: '1px solid #e2e8f0' }}>
                    <label style={{ display: 'flex', alignItems: 'center', gap: '8px', fontWeight: '600', cursor: 'pointer', margin: 0, fontSize: '0.85rem' }}>
                      <input 
                        type="checkbox" 
                        checked={samacheerEnabled} 
                        onChange={(e) => setSamacheerEnabled(e.target.checked)} 
                      />
                      Samacheer Textbooks Enabled
                    </label>
                    
                    {samacheerEnabled && (
                      <div style={{ display: 'flex', gap: '16px', marginTop: '10px', alignItems: 'center', flexWrap: 'wrap' }}>
                        <label style={{ display: 'flex', alignItems: 'center', gap: '4px', fontSize: '0.8rem', margin: 0, cursor: 'pointer' }}>
                          <input type="checkbox" checked={samacheerLkg} onChange={e => setSamacheerLkg(e.target.checked)} /> LKG
                        </label>
                        <label style={{ display: 'flex', alignItems: 'center', gap: '4px', fontSize: '0.8rem', margin: 0, cursor: 'pointer' }}>
                          <input type="checkbox" checked={samacheerUkg} onChange={e => setSamacheerUkg(e.target.checked)} /> UKG
                        </label>
                        <div style={{ display: 'flex', alignItems: 'center', gap: '8px', flex: 1, minWidth: '150px' }}>
                          <span style={{ fontSize: '0.8rem', whiteSpace: 'nowrap' }}>Classes:</span>
                          <input 
                            type="text" 
                            className="form-control" 
                            style={{ padding: '4px 8px', height: 'auto', fontSize: '0.8rem' }}
                            placeholder="e.g. 8-12"
                            value={samacheerRangeText} 
                            onChange={(e) => setSamacheerRangeText(e.target.value)}
                          />
                        </div>
                      </div>
                    )}
                  </div>

                  {/* Notebook Checkbox & Ranges */}
                  <div style={{ background: '#f8fafc', padding: '12px', borderRadius: '6px', marginBottom: '12px', border: '1px solid #e2e8f0' }}>
                    <label style={{ display: 'flex', alignItems: 'center', gap: '8px', fontWeight: '600', cursor: 'pointer', margin: 0, fontSize: '0.85rem' }}>
                      <input 
                        type="checkbox" 
                        checked={notebookEnabled} 
                        onChange={(e) => setNotebookEnabled(e.target.checked)} 
                      />
                      Notebook Benefit Enabled
                    </label>
                    
                    {notebookEnabled && (
                      <div style={{ display: 'flex', gap: '16px', marginTop: '10px', alignItems: 'center', flexWrap: 'wrap' }}>
                        <label style={{ display: 'flex', alignItems: 'center', gap: '4px', fontSize: '0.8rem', margin: 0, cursor: 'pointer' }}>
                          <input type="checkbox" checked={notebookLkg} onChange={e => setNotebookLkg(e.target.checked)} /> LKG
                        </label>
                        <label style={{ display: 'flex', alignItems: 'center', gap: '4px', fontSize: '0.8rem', margin: 0, cursor: 'pointer' }}>
                          <input type="checkbox" checked={notebookUkg} onChange={e => setNotebookUkg(e.target.checked)} /> UKG
                        </label>
                        <div style={{ display: 'flex', alignItems: 'center', gap: '8px', flex: 1, minWidth: '150px' }}>
                          <span style={{ fontSize: '0.8rem', whiteSpace: 'nowrap' }}>Classes:</span>
                          <input 
                            type="text" 
                            className="form-control" 
                            style={{ padding: '4px 8px', height: 'auto', fontSize: '0.8rem' }}
                            placeholder="e.g. 1-12"
                            value={notebookRangeText} 
                            onChange={(e) => setNotebookRangeText(e.target.value)}
                          />
                        </div>
                      </div>
                    )}
                  </div>
                </div>
              </div>
              <div className="modal-footer" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                {selectedSchool ? (
                  <button 
                    type="button" 
                    className="btn btn-danger" 
                    style={{ backgroundColor: '#ef4444', color: '#ffffff', border: 'none', display: 'flex', alignItems: 'center', gap: '6px' }}
                    onClick={() => {
                      setIsModalOpen(false);
                      openDeleteConfirm(selectedSchool);
                    }}
                  >
                    <Trash2 size={16} /> Delete School
                  </button>
                ) : (
                  <div />
                )}
                <div style={{ display: 'flex', gap: '8px' }}>
                  <button type="button" className="btn btn-secondary" onClick={() => setIsModalOpen(false)}>
                    Cancel
                  </button>
                  <button type="submit" className="btn btn-primary">
                    {selectedSchool ? 'Update' : 'Save'}
                  </button>
                </div>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Delete Confirmation Modal */}
      {isDeleteConfirmOpen && (
        <div className="modal-overlay">
          <div className="modal-content" style={{ maxWidth: '450px' }}>
            <div className="modal-header">
              <h2 className="modal-title" style={{ display: 'flex', alignItems: 'center', gap: '8px', color: 'var(--accent-rose)' }}>
                <AlertTriangle size={20} /> Danger: Confirm Delete
              </h2>
              <button className="modal-close" onClick={() => setIsDeleteConfirmOpen(false)}>
                <X size={20} />
              </button>
            </div>
            <div className="modal-body">
              <p>Are you sure you want to delete school <strong>{selectedSchool?.name} ({selectedSchool?.code})</strong>?</p>
              <div className="alert alert-danger" style={{ marginTop: '12px', fontSize: '0.8rem' }}>
                <strong>WARNING:</strong> Deleting this school will also delete all class student counts recorded under it.
              </div>
            </div>
            <div className="modal-footer">
              <button type="button" className="btn btn-secondary" onClick={() => setIsDeleteConfirmOpen(false)}>
                Cancel
              </button>
              <button type="button" className="btn btn-rose" onClick={handleDelete}>
                Delete School
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export default SchoolManagement;