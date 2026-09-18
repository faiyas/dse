import React, { useContext, useState } from 'react';
import { AppContext } from '../context/AppContext';
import { Search, Plus, Edit, Trash2, X, AlertTriangle, Settings } from 'lucide-react';
import ExcelImportExport from '../components/ExcelImportExport';
import { api } from '../services/endpoints';

const RegionManagement = () => {
  const { regions, statuses, addRegion, updateRegion, deleteRegion, refreshData } = useContext(AppContext);
  
  // Search & Filter state
  const [search, setSearch] = useState('');
  const [statusFilter, setStatusFilter] = useState('All');
  const [currentPage, setCurrentPage] = useState(1);
  const itemsPerPage = 5;

  // Modal state
  const [isModalOpen, setIsModalOpen] = useState(false);
  const [isDeleteConfirmOpen, setIsDeleteConfirmOpen] = useState(false);
  const [selectedRegion, setSelectedRegion] = useState(null);
  
  // Form fields
  const [name, setName] = useState('');
  const [code, setCode] = useState('');
  const [description, setDescription] = useState('');
  const [status, setStatus] = useState('Active');
  const [headName, setHeadName] = useState('');
  const [headPosition, setHeadPosition] = useState('');
  const [mobileNumber, setMobileNumber] = useState('');
  
  // Errors state
  const [error, setError] = useState('');

  // Handle open Add Modal
  const openAddModal = () => {
    setSelectedRegion(null);
    setName('');
    setCode('');
    setDescription('');
    setStatus(statuses[0]?.name || 'Active');
    setHeadName('');
    setHeadPosition('');
    setMobileNumber('');
    setError('');
    setIsModalOpen(true);
  };

  // Handle open Edit Modal
  const openEditModal = (region) => {
    setSelectedRegion(region);
    setName(region.name);
    setCode(region.code);
    setDescription(region.description);
    setStatus(region.status || statuses[0]?.name || 'Active');
    setHeadName(region.headName || '');
    setHeadPosition(region.headPosition || '');
    setMobileNumber(region.mobileNumber || '');
    setError('');
    setIsModalOpen(true);
  };

  // Validate and Save
  const handleSave = (e) => {
    e.preventDefault();
    if (!name.trim() || !code.trim()) {
      setError('Region Name and Region Code are required.');
      return;
    }

    // Check if code is unique (excluding self)
    const duplicate = regions.find(
      r => r.code.toLowerCase() === code.trim().toLowerCase() && 
      (!selectedRegion || r.id !== selectedRegion.id)
    );
    if (duplicate) {
      
      setError('Region Code must be unique.');
      return;
    }

    const payload = {
      name: name.trim(),
      code: code.trim().toUpperCase(),
      description: description.trim(),
      status,
      headName: headName.trim(),
      headPosition: headPosition.trim(),
      mobileNumber: mobileNumber.trim()
    };

    if (selectedRegion) {
      updateRegion({ ...payload, id: selectedRegion.id });
    } else {
      addRegion(payload);
    }
    
    setIsModalOpen(false);
  };

  // Confirm delete dialog
  const openDeleteConfirm = (region) => {
    setSelectedRegion(region);
    setIsDeleteConfirmOpen(true);
  };

  const handleDelete = () => {
    if (selectedRegion) {
      deleteRegion(selectedRegion.id);
      setIsDeleteConfirmOpen(false);
      setSelectedRegion(null);
    }
  };

  // Filter & Search regions
  const filteredRegions = regions.filter(r => {
    const matchesSearch = r.name.toLowerCase().includes(search.toLowerCase()) || 
                          r.code.toLowerCase().includes(search.toLowerCase()) ||
                          (r.headName && r.headName.toLowerCase().includes(search.toLowerCase()));
    const matchesStatus = statusFilter === 'All' || r.status === statusFilter;
    return matchesSearch && matchesStatus;
  });

  // Pagination Math
  const totalItems = filteredRegions.length;
  const totalPages = Math.ceil(totalItems / itemsPerPage);
  const indexOfLastItem = currentPage * itemsPerPage;
  const indexOfFirstItem = indexOfLastItem - itemsPerPage;
  const currentItems = filteredRegions.slice(indexOfFirstItem, indexOfLastItem);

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
          <h1>Region Management</h1>
          <p>Configure regional hubs and geographic administration circles.</p>
        </div>
        <button className="btn btn-primary" onClick={openAddModal}>
          <Plus size={18} /> Add Region
        </button>
      </div>

      {/* Excel Import/Export */}
      <ExcelImportExport
        moduleName="Regions"
        onDownloadTemplate={api.downloadRegionTemplate}
        onUpload={api.uploadRegions}
        onSuccess={refreshData}
      />

      {/* Controls panel */}
      <div className="controls-panel card" style={{ background: '#ffffff', borderRadius: '16px', border: '1px solid var(--border-color)', marginBottom: '24px', display: 'flex', flexDirection: 'column', overflow: 'visible' }}>
        <div style={{ padding: '16px 24px', borderBottom: '1px solid var(--border-color)', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <h4 style={{ fontSize: '1.05rem', fontWeight: '700', margin: 0, display: 'flex', alignItems: 'center', gap: '8px' }}>
            <Settings size={18} style={{ color: 'var(--text-muted)' }} />
            Region Management Filters
          </h4>
        </div>
        
        <div style={{ padding: '20px 24px', display: 'flex', flexWrap: 'wrap', gap: '16px' }}>
          <div className="search-input-wrapper">
            <Search className="search-icon" />
            <input 
              type="text" 
              placeholder="Search by name or code..." 
              className="form-control"
              value={search}
              onChange={(e) => { setSearch(e.target.value); setCurrentPage(1); }}
            />
          </div>
          
          <div className="filters-wrapper">
            <select 
              className="select-filter"
              value={statusFilter}
              onChange={(e) => { setStatusFilter(e.target.value); setCurrentPage(1); }}
            >
              <option value="All">All Statuses</option>
              {statuses.map(s => (
                <option key={s.id} value={s.name}>{s.name}</option>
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
                <th>Region Code</th>
                <th>Region Name</th>
                <th>Region Head</th>
                <th>Position</th>
                <th>Contact</th>
                <th>Status</th>
                <th style={{ width: '100px' }}>Actions</th>
              </tr>
            </thead>
            <tbody>
              {currentItems.length === 0 ? (
                <tr>
                  <td colSpan="5">
                    <div className="empty-state">No regions found.</div>
                  </td>
                </tr>
              ) : (
                currentItems.map((region) => (
                  <tr key={region.id}>
                    <td><strong>{region.code}</strong></td>
                    <td>{region.name}</td>
                    <td>{region.headName || <span style={{ color: 'var(--text-muted)' }}>Not Assigned</span>}</td>
                    <td>{region.headPosition || <span style={{ color: 'var(--text-muted)' }}>-</span>}</td>
                    <td>{region.mobileNumber || <span style={{ color: 'var(--text-muted)' }}>-</span>}</td>
                    <td>
                      <span className={`badge ${region.status === 'Inactive' ? 'badge-inactive' : 'badge-active'}`}>
                        {region.status || 'Active'}
                      </span>
                    </td>
                    <td>
                      <div className="actions-cell">
                        <button className="btn-action edit" title="Edit" onClick={() => openEditModal(region)}>
                          <Edit size={16} />
                        </button>
                        <button className="btn-action delete" title="Delete" onClick={() => openDeleteConfirm(region)}>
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
              Showing {indexOfFirstItem + 1} to {Math.min(indexOfLastItem, totalItems)} of {totalItems} regions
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
              <h2 className="modal-title">{selectedRegion ? 'Edit Region' : 'Add Region'}</h2>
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
                  <label className="form-label">Region Code *</label>
                  <input 
                    type="text" 
                    className="form-control" 
                    placeholder="e.g. REG-NORTH"
                    value={code}
                    onChange={(e) => setCode(e.target.value)}
                    required
                  />
                </div>

                <div className="form-group">
                  <label className="form-label">Region Name *</label>
                  <input 
                    type="text" 
                    className="form-control" 
                    placeholder="e.g. North Directorate"
                    value={name}
                    onChange={(e) => setName(e.target.value)}
                    required
                  />
                </div>

                <div className="form-group">
                  <label className="form-label">Description</label>
                  <textarea 
                    className="form-control" 
                    placeholder="Optional description of the region..."
                    value={description}
                    onChange={(e) => setDescription(e.target.value)}
                  />
                </div>

                <div className="form-group">
                  <label className="form-label">Region Head Name</label>
                  <input 
                    type="text" 
                    className="form-control" 
                    placeholder="e.g. Mr. Rajesh Kumar"
                    value={headName}
                    onChange={(e) => setHeadName(e.target.value)}
                  />
                </div>

                <div className="form-group">
                  <label className="form-label">Region Head Position</label>
                  <input 
                    type="text" 
                    className="form-control" 
                    placeholder="e.g. Regional Director"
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

                <div className="form-group">
                  <label className="form-label">Status</label>
                  <select 
                    className="form-control"
                    value={status}
                    onChange={(e) => setStatus(e.target.value)}
                  >
                    {statuses.map(s => (
                      <option key={s.id} value={s.name}>{s.name}</option>
                    ))}
                  </select>
                </div>
              </div>
              <div className="modal-footer">
                <button type="button" className="btn btn-secondary" onClick={() => setIsModalOpen(false)}>
                  Cancel
                </button>
                <button type="submit" className="btn btn-primary">
                  {selectedRegion ? 'Update' : 'Save'}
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
              <p>Are you sure you want to delete region <strong>{selectedRegion?.name} ({selectedRegion?.code})</strong>?</p>
              <div className="alert alert-danger" style={{ marginTop: '12px', fontSize: '0.8rem' }}>
                <strong>WARNING:</strong> Deleting this region will also cascade and delete all associated zones, schools, and student counts. This action is irreversible.
              </div>
            </div>
            <div className="modal-footer">
              <button type="button" className="btn btn-secondary" onClick={() => setIsDeleteConfirmOpen(false)}>
                Cancel
              </button>
              <button type="button" className="btn btn-rose" onClick={handleDelete}>
                Delete Region
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export default RegionManagement;