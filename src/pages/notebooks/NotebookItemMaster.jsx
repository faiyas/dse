import React, { useContext, useState } from 'react';
import { AppContext } from '../../context/AppContext';
import { Search, Plus, Edit, Trash2, X, AlertTriangle, BookMarked, Settings } from 'lucide-react';
import { api } from '../../services/endpoints';
import ExcelImportExport from '../../components/ExcelImportExport';

const NotebookItemMaster = () => {
  const { notebookItems, statuses, addNotebookItem, updateNotebookItem, deleteNotebookItem, refreshData } = useContext(AppContext);

  // Search & Filters
  const [search, setSearch] = useState('');
  const [statusFilter, setStatusFilter] = useState('All');
  const [currentPage, setCurrentPage] = useState(1);
  const itemsPerPage = 8;

  // Modals
  const [isModalOpen, setIsModalOpen] = useState(false);
  const [isDeleteConfirmOpen, setIsDeleteConfirmOpen] = useState(false);
  const [selectedItem, setSelectedItem] = useState(null);

  const [name, setName] = useState('');
  const [cost, setCost] = useState('0.00');
  const [oldStock, setOldStock] = useState(0);
  const [status, setStatus] = useState('Active');
  const [error, setError] = useState('');

  // Modal actions
  const openAddModal = () => {
    setSelectedItem(null);
    setName('');
    setCost('0.00');
    setOldStock(0);
    setStatus(statuses[0]?.name || 'Active');
    setError('');
    setIsModalOpen(true);
  };

  const openEditModal = (item) => {
    setSelectedItem(item);
    setName(item.name);
    setCost(item.cost || '0.00');
    setOldStock(item.oldStock || 0);
    setStatus(item.status || statuses[0]?.name || 'Active');
    setError('');
    setIsModalOpen(true);
  };

  const handleSave = async (e) => {
    e.preventDefault();
    if (!name.trim()) {
      setError('Notebook Item Name is required.');
      return;
    }

    const duplicate = notebookItems.find(
      i => i.name.toLowerCase() === name.trim().toLowerCase() &&
      (!selectedItem || i.id !== selectedItem.id)
    );
    if (duplicate) {
      setError('Notebook Item Name must be unique.');
      return;
    }

    const parsedCost = parseFloat(cost);
    if (isNaN(parsedCost) || parsedCost < 0) {
      setError('Notebook Cost must be a valid positive number.');
      return;
    }

    const payload = { name: name.trim(), cost: parsedCost.toFixed(2), oldStock: parseInt(oldStock) || 0, status };

    try {
      if (selectedItem) {
        await updateNotebookItem({ ...payload, id: selectedItem.id });
      } else {
        await addNotebookItem(payload);
      }
      setIsModalOpen(false);
    } catch (err) {
      setError(err.message || 'An error occurred.');
    }
  };

  const openDeleteConfirm = (item) => {
    setSelectedItem(item);
    setIsDeleteConfirmOpen(true);
  };

  const handleDelete = async () => {
    if (selectedItem) {
      await deleteNotebookItem(selectedItem.id);
      setIsDeleteConfirmOpen(false);
      setSelectedItem(null);
    }
  };

  // Filter
  const filteredItems = (notebookItems || []).filter(i => {
    const matchesSearch = i.name.toLowerCase().includes(search.toLowerCase());
    const matchesStatus = statusFilter === 'All' || i.status === statusFilter;
    return matchesSearch && matchesStatus;
  });

  // Pagination
  const totalItems = filteredItems.length;
  const totalPages = Math.ceil(totalItems / itemsPerPage);
  const indexOfLastItem = currentPage * itemsPerPage;
  const indexOfFirstItem = indexOfLastItem - itemsPerPage;
  const currentItems = filteredItems.slice(indexOfFirstItem, indexOfLastItem);

  return (
    <div>
      <div className="page-header">
        <div className="page-title-group">
          <h1>Notebook Item Master</h1>
          <p>Define the complete catalog of notebook types (e.g. 40-Page, 80-Page, Long Book) that can be distributed to students.</p>
        </div>
        <button className="btn btn-primary" onClick={openAddModal}>
          <Plus size={18} /> Add Notebook Item
        </button>
      </div>

      {/* Excel Import/Export */}
      <ExcelImportExport
        moduleName="Notebook Items"
        onDownloadTemplate={api.downloadNotebookItemTemplate}
        onUpload={api.uploadNotebookItems}
        onSuccess={refreshData}
      />

      {/* Controls panel */}
      <div className="controls-panel card" style={{ background: '#ffffff', borderRadius: '16px', border: '1px solid var(--border-color)', marginBottom: '24px', display: 'flex', flexDirection: 'column', overflow: 'visible' }}>
        <div style={{ padding: '16px 24px', borderBottom: '1px solid var(--border-color)', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <h4 style={{ fontSize: '1.05rem', fontWeight: '700', margin: 0, display: 'flex', alignItems: 'center', gap: '8px' }}>
            <Settings size={18} style={{ color: 'var(--text-muted)' }} />
            Notebook Directory Filters
          </h4>
        </div>
        
        <div style={{ padding: '20px 24px', display: 'flex', flexWrap: 'wrap', gap: '16px' }}>
          <div className="search-input-wrapper">
            <Search className="search-icon" />
            <input
              type="text"
              placeholder="Search notebook items by name..."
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
              <option value="All">All Status</option>
              {statuses.map(s => (
                <option key={s.id} value={s.name}>{s.name}</option>
              ))}
            </select>
          </div>
        </div>
      </div>

      {/* Summary badge */}
      <div style={{ display: 'flex', gap: '12px', marginBottom: '16px', flexWrap: 'wrap' }}>
        <div style={{
          background: 'linear-gradient(135deg, rgba(79,70,229,0.08) 0%, rgba(79,70,229,0.04) 100%)',
          border: '1px solid rgba(79,70,229,0.15)', borderRadius: '10px', padding: '12px 20px',
          display: 'flex', alignItems: 'center', gap: '12px'
        }}>
          <BookMarked size={20} color="#4f46e5" />
          <div>
            <div style={{ fontSize: '1.4rem', fontWeight: '800', color: '#4f46e5', lineHeight: 1 }}>
              {notebookItems?.length || 0}
            </div>
            <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', fontWeight: '500' }}>Total Notebook Types</div>
          </div>
        </div>
        <div style={{
          background: 'linear-gradient(135deg, rgba(16,185,129,0.08) 0%, rgba(16,185,129,0.04) 100%)',
          border: '1px solid rgba(16,185,129,0.15)', borderRadius: '10px', padding: '12px 20px',
          display: 'flex', alignItems: 'center', gap: '12px'
        }}>
          <BookMarked size={20} color="#059669" />
          <div>
            <div style={{ fontSize: '1.4rem', fontWeight: '800', color: '#059669', lineHeight: 1 }}>
              {notebookItems?.filter(i => i.status !== 'Inactive').length || 0}
            </div>
            <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', fontWeight: '500' }}>Active Items</div>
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
                <th>Notebook Item Name</th>
                <th>Unit Cost (₹)</th>
                <th>Old Stock</th>
                <th>Status</th>
                <th style={{ width: '100px' }}>Actions</th>
              </tr>
            </thead>
            <tbody>
              {currentItems.length === 0 ? (
                <tr>
                  <td colSpan="6">
                    <div className="empty-state">No notebook items found.</div>
                  </td>
                </tr>
              ) : (
                currentItems.map((item) => (
                  <tr key={item.id}>
                    <td><code>{item.id}</code></td>
                    <td>
                      <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
                        <BookMarked size={16} color="#4f46e5" />
                        <strong>{item.name}</strong>
                      </div>
                    </td>
                    <td><strong style={{ color: 'var(--primary)' }}>₹{item.cost || '0.00'}</strong></td>
                    <td style={{ fontWeight: '700', color: '#10b981' }}>{item.oldStock || 0}</td>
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

        {/* Pagination */}
        {totalPages > 1 && (
          <div className="pagination">
            <span className="pagination-info">
              Showing {indexOfFirstItem + 1} to {Math.min(indexOfLastItem, totalItems)} of {totalItems} items
            </span>
            <div className="pagination-btns">
              <button className="btn btn-secondary" onClick={() => setCurrentPage(p => Math.max(1, p - 1))} disabled={currentPage === 1}>Previous</button>
              <button className="btn btn-secondary" onClick={() => setCurrentPage(p => Math.min(totalPages, p + 1))} disabled={currentPage === totalPages}>Next</button>
            </div>
          </div>
        )}
      </div>

      {/* Save Modal */}
      {isModalOpen && (
        <div className="modal-overlay">
          <div className="modal-content">
            <div className="modal-header">
              <h2 className="modal-title">{selectedItem ? 'Edit Notebook Item' : 'Add Notebook Item'}</h2>
              <button className="modal-close" onClick={() => setIsModalOpen(false)}><X size={20} /></button>
            </div>
            <form onSubmit={handleSave}>
              <div className="modal-body">
                {error && <div className="alert alert-danger"><span>{error}</span></div>}
                <div className="form-group">
                  <label className="form-label">Item Name *</label>
                  <input
                    type="text"
                    className="form-control"
                    placeholder="e.g. 40-Page Notebook, 80-Page Ruled Notebook, Long Book"
                    value={name}
                    onChange={(e) => setName(e.target.value)}
                    required
                  />
                </div>
                <div className="form-group">
                  <label className="form-label">Unit Cost (₹) *</label>
                  <input
                    type="number"
                    step="0.01"
                    min="0"
                    className="form-control"
                    placeholder="0.00"
                    value={cost}
                    onChange={(e) => setCost(e.target.value)}
                    required
                  />
                </div>
                <div className="form-group">
                  <label className="form-label">Old Stock</label>
                  <input
                    type="number"
                    className="form-control"
                    placeholder="0"
                    value={oldStock}
                    onChange={(e) => setOldStock(e.target.value)}
                    min="0"
                  />
                </div>
                <div className="form-group">
                  <label className="form-label">Status</label>
                  <select className="form-control" value={status} onChange={(e) => setStatus(e.target.value)}>
                    {statuses.map(s => (
                      <option key={s.id} value={s.name}>{s.name}</option>
                    ))}
                  </select>
                </div>
              </div>
              <div className="modal-footer">
                <button type="button" className="btn btn-secondary" onClick={() => setIsModalOpen(false)}>Cancel</button>
                <button type="submit" className="btn btn-primary">{selectedItem ? 'Update' : 'Save'}</button>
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
              <button className="modal-close" onClick={() => setIsDeleteConfirmOpen(false)}><X size={20} /></button>
            </div>
            <div className="modal-body">
              <p>Are you sure you want to delete notebook item <strong>{selectedItem?.name}</strong>?</p>
              <div className="alert alert-danger" style={{ marginTop: '12px', fontSize: '0.8rem' }}>
                <strong>WARNING:</strong> Deleting this item will remove it from all Notebook Configurations and Requirements.
              </div>
            </div>
            <div className="modal-footer">
              <button type="button" className="btn btn-secondary" onClick={() => setIsDeleteConfirmOpen(false)}>Cancel</button>
              <button type="button" className="btn btn-rose" onClick={handleDelete}>Delete Item</button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export default NotebookItemMaster;
