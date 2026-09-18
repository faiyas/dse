import React, { useContext, useState } from 'react';
import { AppContext } from '../../context/AppContext';
import { Search, Plus, Edit, Trash2, X, AlertTriangle, Settings } from 'lucide-react';
import ExcelImportExport from '../../components/ExcelImportExport';
import { api } from '../../services/endpoints';

const ZoneManagement = () => {
  const { zones, regions, addZone, updateZone, deleteZone, refreshData } = useContext(AppContext);

  // Search & Filter state
  const [search, setSearch] = useState('');
  const [regionFilter, setRegionFilter] = useState('All');
  const [currentPage, setCurrentPage] = useState(1);
  const itemsPerPage = 5;

  // Modal state
  const [isModalOpen, setIsModalOpen] = useState(false);
  const [isDeleteConfirmOpen, setIsDeleteConfirmOpen] = useState(false);
  const [selectedZone, setSelectedZone] = useState(null);

  // Form fields
  const [name, setName] = useState('');
  const [code, setCode] = useState('');
  const [regionId, setRegionId] = useState('');
  const [headName, setHeadName] = useState('');
  const [headPosition, setHeadPosition] = useState('');
  const [mobileNumber, setMobileNumber] = useState('');

  // Errors state
  const [error, setError] = useState('');

  // Helpers
  const getRegionName = (rId) => {
    const reg = regions.find(r => r.id === rId);
    return reg ? reg.name : <span style={{ color: 'var(--text-muted)' }}>Unknown Region</span>;
  };

  // Open modals
  const openAddModal = () => {
    setSelectedZone(null);
    setName('');
    setCode('');
    setRegionId(regions[0]?.id || '');
    setHeadName('');
    setHeadPosition('');
    setMobileNumber('');
    setError('');
    setIsModalOpen(true);
  };

  const openEditModal = (zone) => {
    setSelectedZone(zone);
    setName(zone.name);
    setCode(zone.code);
    setRegionId(zone.regionId);
    setHeadName(zone.headName || '');
    setHeadPosition(zone.headPosition || '');
    setMobileNumber(zone.mobileNumber || '');
    setError('');
    setIsModalOpen(true);
  };

  // Validate and Save
  const handleSave = (e) => {
    e.preventDefault();
    if (!name.trim() || !code.trim() || !regionId) {
      setError('Zone Name, Zone Code, and Assigned Region are required.');
      return;
    }

    // Check code uniqueness
    const duplicate = zones.find(
      z => z.code.toLowerCase() === code.trim().toLowerCase() && 
      (!selectedZone || z.id !== selectedZone.id)
    );
    if (duplicate) {
      setError('Zone Code must be unique.');
      return;
    }

    const payload = {
      name: name.trim(),
      code: code.trim().toUpperCase(),
      regionId,
      headName: headName.trim(),
      headPosition: headPosition.trim(),
      mobileNumber: mobileNumber.trim()
    };

    if (selectedZone) {
      updateZone({ ...payload, id: selectedZone.id });
    } else {
      addZone(payload);
    }

    setIsModalOpen(false);
  };

  // Confirm delete
  const openDeleteConfirm = (zone) => {
    setSelectedZone(zone);
    setIsDeleteConfirmOpen(true);
  };

  const handleDelete = () => {
    if (selectedZone) {
      deleteZone(selectedZone.id);
      setIsDeleteConfirmOpen(false);
      setSelectedZone(null);
    }
  };

  // Filter & Search zones
  const filteredZones = zones.filter(z => {
    const matchesSearch = z.name.toLowerCase().includes(search.toLowerCase()) || 
                          z.code.toLowerCase().includes(search.toLowerCase()) ||
                          (z.headName && z.headName.toLowerCase().includes(search.toLowerCase()));
    const matchesRegion = regionFilter === 'All' || z.regionId === regionFilter;
    return matchesSearch && matchesRegion;
  });

  // Pagination Math
  const totalItems = filteredZones.length;
  const totalPages = Math.ceil(totalItems / itemsPerPage);
  const indexOfLastItem = currentPage * itemsPerPage;
  const indexOfFirstItem = indexOfLastItem - itemsPerPage;
  const currentItems = filteredZones.slice(indexOfFirstItem, indexOfLastItem);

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
          <h1>Zone Management</h1>
          <p>Map zones to regions and assign administrative zonal heads.</p>
        </div>
        <button 
          className="btn btn-primary" 
          onClick={openAddModal}
          disabled={regions.length === 0}
        >
          <Plus size={18} /> Add Zone
        </button>
      </div>

      {regions.length === 0 && (
        <div className="alert alert-danger">
          <span>You must create at least one <strong>Region</strong> before creating a Zone.</span>
        </div>
      )}

      {/* Excel Import/Export */}
      <ExcelImportExport
        moduleName="Zones"
        onDownloadTemplate={api.downloadZoneTemplate}
        onUpload={api.uploadZones}
        onSuccess={refreshData}
      />

      {/* Controls panel */}
      <div className="controls-panel card" style={{ background: '#ffffff', borderRadius: '16px', border: '1px solid var(--border-color)', marginBottom: '24px', display: 'flex', flexDirection: 'column', overflow: 'visible' }}>
        <div style={{ padding: '16px 24px', borderBottom: '1px solid var(--border-color)', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <h4 style={{ fontSize: '1.05rem', fontWeight: '700', margin: 0, display: 'flex', alignItems: 'center', gap: '8px' }}>
            <Settings size={18} style={{ color: 'var(--text-muted)' }} />
            Zone Management Filters
          </h4>
        </div>
        
        <div style={{ padding: '20px 24px', display: 'flex', flexWrap: 'wrap', gap: '16px' }}>
          <div className="search-input-wrapper">
            <Search className="search-icon" />
            <input 
              type="text" 
              placeholder="Search by name, code, or head..." 
              className="form-control"
              value={search}
              onChange={(e) => { setSearch(e.target.value); setCurrentPage(1); }}
            />
          </div>
          
          <div className="filters-wrapper">
            <select 
              className="select-filter"
              value={regionFilter}
              onChange={(e) => { setRegionFilter(e.target.value); setCurrentPage(1); }}
            >
              <option value="All">All Regions</option>
              {regions.map(r => (
                <option key={r.id} value={r.id}>{r.name}</option>
              ))}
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
                <th>Zone Code</th>
                <th>Zone Name</th>
                <th>Assigned Region</th>
                <th>Zone Head</th>
                <th>Position</th>
                <th>Contact</th>
                <th style={{ width: '100px' }}>Actions</th>
              </tr>
            </thead>
            <tbody>
              {currentItems.length === 0 ? (
                <tr>
                  <td colSpan="7">
                    <div className="empty-state">No zones found.</div>
                  </td>
                </tr>
              ) : (
                currentItems.map((zone) => (
                  <tr key={zone.id}>
                    <td><strong>{zone.code}</strong></td>
                    <td>{zone.name}</td>
                    <td>{getRegionName(zone.regionId)}</td>
                    <td>{zone.headName || <span style={{ color: 'var(--text-muted)' }}>Not Assigned</span>}</td>
                    <td>{zone.headPosition || <span style={{ color: 'var(--text-muted)' }}>-</span>}</td>
                    <td>{zone.mobileNumber || <span style={{ color: 'var(--text-muted)' }}>-</span>}</td>
                    <td>
                      <div className="actions-cell">
                        <button className="btn-action edit" title="Edit" onClick={() => openEditModal(zone)}>
                          <Edit size={16} />
                        </button>
                        <button className="btn-action delete" title="Delete" onClick={() => openDeleteConfirm(zone)}>
                          <Trash2 size={16} />
                        </button>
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
              Showing {indexOfFirstItem + 1} to {Math.min(indexOfLastItem, totalItems)} of {totalItems} zones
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
          <div className="modal-content">
            <div className="modal-header">
              <h2 className="modal-title">{selectedZone ? 'Edit Zone' : 'Add Zone'}</h2>
              <button className="modal-close" onClick={() => setIsModalOpen(false)}>
                <X size={20} />
              </button>
            </div>
            <form onSubmit={handleSave}>
              <div className="modal-body">
                {error && (
                  <div className="alert alert-danger">
                    <span>{error}</span>
                  </div>
                )}
                
                <div className="form-group">
                  <label className="form-label">Zone Code *</label>
                  <input 
                    type="text" 
                    className="form-control" 
                    placeholder="e.g. ZN-NORTH-A"
                    value={code}
                    onChange={(e) => setCode(e.target.value)}
                    required
                  />
                </div>

                <div className="form-group">
                  <label className="form-label">Zone Name *</label>
                  <input 
                    type="text" 
                    className="form-control" 
                    placeholder="e.g. North-Alpha Zone"
                    value={name}
                    onChange={(e) => setName(e.target.value)}
                    required
                  />
                </div>

                <div className="form-group">
                  <label className="form-label">Assigned Region *</label>
                  <select 
                    className="form-control"
                    value={regionId}
                    onChange={(e) => setRegionId(e.target.value)}
                    required
                  >
                    {regions.map(r => (
                      <option key={r.id} value={r.id}>{r.name} ({r.code})</option>
                    ))}
                  </select>
                </div>

                <div className="form-group">
                  <label className="form-label">Zone Head Name</label>
                  <input 
                    type="text" 
                    className="form-control" 
                    placeholder="e.g. Mr. Rajesh Kumar"
                    value={headName}
                    onChange={(e) => setHeadName(e.target.value)}
                  />
                </div>

                <div className="form-group">
                  <label className="form-label">Zone Head Position</label>
                  <input 
                    type="text" 
                    className="form-control" 
                    placeholder="e.g. Zonal Coordinator"
                    value={headPosition}
                    onChange={(e) => setHeadPosition(e.target.value)}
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
              <div className="modal-footer">
                <button type="button" className="btn btn-secondary" onClick={() => setIsModalOpen(false)}>
                  Cancel
                </button>
                <button type="submit" className="btn btn-primary">
                  {selectedZone ? 'Update' : 'Save'}
                </button>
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
              <p>Are you sure you want to delete zone <strong>{selectedZone?.name} ({selectedZone?.code})</strong>?</p>
              <div className="alert alert-danger" style={{ marginTop: '12px', fontSize: '0.8rem' }}>
                <strong>WARNING:</strong> Deleting this zone will cascade and delete all associated schools and student counts under it. This action is permanent.
              </div>
            </div>
            <div className="modal-footer">
              <button type="button" className="btn btn-secondary" onClick={() => setIsDeleteConfirmOpen(false)}>
                Cancel
              </button>
              <button type="button" className="btn btn-rose" onClick={handleDelete}>
                Delete Zone
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export default ZoneManagement;