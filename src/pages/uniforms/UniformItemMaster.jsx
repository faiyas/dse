import React, { useContext, useState } from 'react';
import { AppContext } from '../../context/AppContext';
import { Search, Plus, Edit, Trash2, X, AlertTriangle, Settings } from 'lucide-react';
import ExcelImportExport from '../../components/ExcelImportExport';
import { api } from '../../services/endpoints';

const UniformItemMaster = () => {
  const { uniformItems, genders, statuses, addUniformItem, updateUniformItem, deleteUniformItem, refreshData } = useContext(AppContext);

  // Search & Filters
  const [search, setSearch] = useState('');
  const [genderFilter, setGenderFilter] = useState('All');
  const [currentPage, setCurrentPage] = useState(1);
  const itemsPerPage = 5;

  // Modals
  const [isModalOpen, setIsModalOpen] = useState(false);
  const [isDeleteConfirmOpen, setIsDeleteConfirmOpen] = useState(false);
  const [selectedItem, setSelectedItem] = useState(null);

  // Form states
  const [name, setName] = useState('');
  const [genderType, setGenderType] = useState('Both');
  const [status, setStatus] = useState('Active');
  
  // Errors state
  const [error, setError] = useState('');

  // Modals actions
  const openAddModal = () => {
    setSelectedItem(null);
    setName('');
    setGenderType(genders.find(g => g.name === 'Both')?.name || genders[0]?.name || 'Both');
    setStatus(statuses[0]?.name || 'Active');
    setError('');
    setIsModalOpen(true);
  };

  const openEditModal = (item) => {
    setSelectedItem(item);
    setName(item.name);
    setGenderType(item.gender_type || item.genderType || genders.find(g => g.name === 'Both')?.name || genders[0]?.name || 'Both');
    setStatus(item.status || statuses[0]?.name || 'Active');
    setError('');
    setIsModalOpen(true);
  };

  // Validate and Save
  const handleSave = (e) => {
    e.preventDefault();
    if (!name.trim()) {
      setError('Item Name is required.');
      return;
    }

    // Check if name is unique (excluding self)
    const duplicate = uniformItems.find(
      i => i.name.toLowerCase() === name.trim().toLowerCase() &&
      (!selectedItem || i.id !== selectedItem.id)
    );
    if (duplicate) {
      setError('Uniform Item Name must be unique.');
      return;
    }

    const payload = {
      name: name.trim(),
      genderType,
      status
    };

    if (selectedItem) {
      updateUniformItem({ ...payload, id: selectedItem.id });
    } else {
      addUniformItem(payload);
    }

    setIsModalOpen(false);
  };

  // Delete actions
  const openDeleteConfirm = (item) => {
    setSelectedItem(item);
    setIsDeleteConfirmOpen(true);
  };

  const handleDelete = () => {
    if (selectedItem) {
      deleteUniformItem(selectedItem.id);
      setIsDeleteConfirmOpen(false);
      setSelectedItem(null);
    }
  };

  // Filter items
  const filteredItems = uniformItems.filter(i => {
    const matchesSearch = i.name.toLowerCase().includes(search.toLowerCase());
    const matchesGender = genderFilter === 'All' || i.genderType === genderFilter;
    return matchesSearch && matchesGender;
  });

  // Pagination Math
  const totalItems = filteredItems.length;
  const totalPages = Math.ceil(totalItems / itemsPerPage);
  const indexOfLastItem = currentPage * itemsPerPage;
  const indexOfFirstItem = indexOfLastItem - itemsPerPage;
  const currentItems = filteredItems.slice(indexOfFirstItem, indexOfLastItem);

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
          <h1>Uniform Item Master</h1>
          <p>Define the complete list of standard items that can be allocated to students.</p>
        </div>
        <button className="btn btn-primary" onClick={openAddModal}>
          <Plus size={18} /> Add Uniform Item
        </button>
      </div>

      {/* Excel Import/Export */}
      <ExcelImportExport
        moduleName="Uniform Items"
        onDownloadTemplate={api.downloadUniformItemTemplate}
        onUpload={api.uploadUniformItems}
        onSuccess={refreshData}
      />

      {/* Controls panel */}
      <div className="controls-panel card" style={{ background: '#ffffff', borderRadius: '16px', border: '1px solid var(--border-color)', marginBottom: '24px', display: 'flex', flexDirection: 'column', overflow: 'visible' }}>
        <div style={{ padding: '16px 24px', borderBottom: '1px solid var(--border-color)', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <h4 style={{ fontSize: '1.05rem', fontWeight: '700', margin: 0, display: 'flex', alignItems: 'center', gap: '8px' }}>
            <Settings size={18} style={{ color: 'var(--text-muted)' }} />
            Uniform Item Filters
          </h4>
        </div>
        
        <div style={{ padding: '20px 24px', display: 'flex', flexWrap: 'wrap', gap: '16px' }}>
          <div className="search-input-wrapper">
            <Search className="search-icon" />
            <input 
              type="text" 
              placeholder="Search uniform items by name..." 
              className="form-control"
              value={search}
              onChange={(e) => { setSearch(e.target.value); setCurrentPage(1); }}
            />
          </div>
          
          <div className="filters-wrapper">
            <select 
              className="select-filter"
              value={genderFilter}
              onChange={(e) => { setGenderFilter(e.target.value); setCurrentPage(1); }}
            >
              <option value="All">All Gender Targets</option>
              {genders.map(g => (
                <option key={g.id} value={g.name}>{g.name}</option>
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
                <th>Item ID</th>
                <th>Item Name</th>
                <th>Gender Target</th>
                <th>Status</th>
                <th style={{ width: '100px' }}>Actions</th>
              </tr>
            </thead>
            <tbody>
              {currentItems.length === 0 ? (
                <tr>
                  <td colSpan="5">
                    <div className="empty-state">No uniform items found.</div>
                  </td>
                </tr>
              ) : (
                currentItems.map((item) => (
                  <tr key={item.id}>
                    <td><code>{item.id}</code></td>
                    <td><strong>{item.name}</strong></td>
                    <td>{item.genderType}</td>
                    <td>
                      <span className={`badge ${item.status === 'Inactive' ? 'badge-inactive' : 'badge-active'}`}>
                        {item.status || 'Active'}
                      </span>
                    </td>
                    <td>
                      <div className="actions-cell">
                        <button className="btn-action edit" title="Edit" onClick={() => openEditModal(item)}>
                          <Edit size={16} />
                        </button>
                        <button className="btn-action delete" title="Delete" onClick={() => openDeleteConfirm(item)}>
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
              Showing {indexOfFirstItem + 1} to {Math.min(indexOfLastItem, totalItems)} of {totalItems} items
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
              <h2 className="modal-title">{selectedItem ? 'Edit Uniform Item' : 'Add Uniform Item'}</h2>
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
                  <label className="form-label">Item Name *</label>
                  <input 
                    type="text" 
                    className="form-control" 
                    placeholder="e.g. Churidar, Shirt, Pant"
                    value={name}
                    onChange={(e) => setName(e.target.value)}
                    required
                  />
                </div>

                <div className="form-group">
                  <label className="form-label">Gender Compatibility</label>
                  <select 
                    className="form-control"
                    value={genderType}
                    onChange={(e) => setGenderType(e.target.value)}
                  >
                    {genders.map(g => (
                      <option key={g.id} value={g.name}>{g.name}</option>
                    ))}
                  </select>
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
                  {selectedItem ? 'Update' : 'Save'}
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
              <p>Are you sure you want to delete uniform item <strong>{selectedItem?.name}</strong>?</p>
              <div className="alert alert-danger" style={{ marginTop: '12px', fontSize: '0.8rem' }}>
                <strong>WARNING:</strong> Deleting this item will also remove it from all Class Uniform Configurations and delete its configured stitching rates in Tailoring Costs.
              </div>
            </div>
            <div className="modal-footer">
              <button type="button" className="btn btn-secondary" onClick={() => setIsDeleteConfirmOpen(false)}>
                Cancel
              </button>
              <button type="button" className="btn btn-rose" onClick={handleDelete}>
                Delete Item
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export default UniformItemMaster;
