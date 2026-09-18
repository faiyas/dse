import React, { useState, useEffect, useContext } from 'react';
import { api } from '../../services/endpoints';
import { Calendar, Plus, Trash2, Edit2, CheckCircle } from 'lucide-react';
import { AppContext } from '../../context/AppContext';

const AcademicYearManagement = () => {
  const { academicYears, refreshData, changeAcademicYear } = useContext(AppContext);
  const [loading, setLoading] = useState(false);
  const [isModalOpen, setIsModalOpen] = useState(false);
  const [editingId, setEditingId] = useState(null);
  
  const [formData, setFormData] = useState({
    name: '',
    start_date: '',
    end_date: '',
    is_active: false
  });

  const handleOpenModal = (year = null) => {
    if (year) {
      setEditingId(year.id);
      setFormData({
        name: year.name,
        start_date: year.start_date || '',
        end_date: year.end_date || '',
        is_active: year.is_active
      });
    } else {
      setEditingId(null);
      setFormData({ name: '', start_date: '', end_date: '', is_active: false });
    }
    setIsModalOpen(true);
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    try {
      let savedId = editingId;
      if (editingId) {
        await api.updateAcademicYear({ id: editingId, ...formData });
      } else {
        const result = await api.createAcademicYear(formData);
        if (result && result.id) savedId = result.id;
      }
      setIsModalOpen(false);
      
      if (formData.is_active && savedId) {
        await changeAcademicYear(savedId);
      } else {
        await refreshData();
      }
    } catch (e) {
      alert(`Failed to save academic year: ${e.message}`);
    }
  };

  const handleDelete = async (id) => {
    if (!window.confirm('Are you sure you want to delete this academic year?')) return;
    try {
      await api.deleteAcademicYear(id);
      await refreshData();
    } catch (e) {
      alert('Failed to delete academic year');
    }
  };

  return (
    <div className="page-container">
      <div className="page-header">
        <div className="page-title-group">
          <h1>Academic Years</h1>
          <p>Manage school calendar years and active status</p>
        </div>
        <div className="header-actions">
          <button className="btn btn-primary" onClick={() => handleOpenModal()}>
            <Plus size={18} />
            Add Academic Year
          </button>
        </div>
      </div>

      <div className="card">
        <div style={{ overflowX: 'auto' }}>
          <table className="data-table">
            <thead>
              <tr>
                <th>YEAR NAME</th>
                <th>START DATE</th>
                <th>END DATE</th>
                <th>STATUS</th>
                <th>ACTIONS</th>
              </tr>
            </thead>
            <tbody>
              {academicYears.length === 0 ? (
                <tr><td colSpan="5" style={{ textAlign: 'center', padding: '32px' }}>No academic years found</td></tr>
              ) : (
                academicYears.map(year => (
                  <tr key={year.id}>
                    <td>
                      <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
                        <div style={{ background: 'rgba(79, 70, 229, 0.1)', padding: '8px', borderRadius: '50%', color: 'var(--primary)' }}>
                          <Calendar size={18} />
                        </div>
                        <span style={{ fontWeight: '600', color: '#1e293b' }}>{year.name}</span>
                      </div>
                    </td>
                    <td>{year.start_date || '-'}</td>
                    <td>{year.end_date || '-'}</td>
                    <td>
                      {year.is_active ? (
                        <span className="badge" style={{ background: 'rgba(16, 185, 129, 0.1)', color: '#059669', border: '1px solid rgba(16, 185, 129, 0.2)' }}>
                          <CheckCircle size={12} style={{ marginRight: '4px' }}/> Active Current Year
                        </span>
                      ) : (
                        <span className="badge" style={{ background: '#f1f5f9', color: '#64748b' }}>Inactive</span>
                      )}
                    </td>
                    <td>
                      <div style={{ display: 'flex', gap: '8px' }}>
                        <button 
                          onClick={() => handleOpenModal(year)}
                          className="btn-action"
                          title="Edit"
                        >
                          <Edit2 size={16} />
                        </button>
                        <button 
                          onClick={() => handleDelete(year.id)}
                          className="btn-action"
                          style={{ color: '#ef4444' }}
                          title="Delete"
                        >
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
      </div>

      {isModalOpen && (
        <div className="modal-overlay">
          <div className="modal-content" style={{ maxWidth: '400px' }}>
            <div className="modal-header">
              <h2>{editingId ? 'Edit Academic Year' : 'New Academic Year'}</h2>
              <button className="modal-close" onClick={() => setIsModalOpen(false)}>×</button>
            </div>
            <form onSubmit={handleSubmit} className="modal-body">
              <div className="form-group">
                <label>Year Name (e.g. 2024-2025) *</label>
                <input 
                  type="text" 
                  className="form-control" 
                  value={formData.name} 
                  onChange={e => setFormData({...formData, name: e.target.value})}
                  required 
                />
              </div>
              <div className="form-group">
                <label>Start Date</label>
                <input 
                  type="date" 
                  className="form-control" 
                  value={formData.start_date} 
                  onChange={e => setFormData({...formData, start_date: e.target.value})}
                />
              </div>
              <div className="form-group">
                <label>End Date</label>
                <input 
                  type="date" 
                  className="form-control" 
                  value={formData.end_date} 
                  onChange={e => setFormData({...formData, end_date: e.target.value})}
                />
              </div>
              <div className="form-group" style={{ marginTop: '16px' }}>
                <label style={{ display: 'flex', alignItems: 'center', gap: '8px', cursor: 'pointer' }}>
                  <input 
                    type="checkbox" 
                    checked={formData.is_active} 
                    onChange={e => setFormData({...formData, is_active: e.target.checked})}
                  />
                  Mark as Active (Current) Year
                </label>
                <p style={{ fontSize: '0.8rem', color: 'var(--text-muted)', marginTop: '4px' }}>
                  Warning: Setting this to active may deactivate other years.
                </p>
              </div>

              <div className="modal-footer" style={{ marginTop: '24px' }}>
                <button type="button" className="btn btn-secondary" onClick={() => setIsModalOpen(false)}>Cancel</button>
                <button type="submit" className="btn btn-primary">{editingId ? 'Save Changes' : 'Create Year'}</button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};

export default AcademicYearManagement;
