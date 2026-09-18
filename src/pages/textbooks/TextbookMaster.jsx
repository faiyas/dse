import React, { useContext, useState } from 'react';
import { AppContext } from '../../context/AppContext';
import { Search, Plus, Edit, Trash2, X, AlertTriangle, Settings } from 'lucide-react';
import { formatCurrency } from '../../utils/calculations';
import ExcelImportExport from '../../components/ExcelImportExport';
import { api } from '../../services/endpoints';

const TextbookMaster = ({ fixedSyllabus = null }) => {
  const {
    textbooks, classLevels, statuses,
    addTextbook, updateTextbook, deleteTextbook, refreshData
  } = useContext(AppContext);

  // Search & Filters
  const [search, setSearch] = useState('');
  const [classFilter, setClassFilter] = useState('All');
  const [syllabusFilter, setSyllabusFilter] = useState(fixedSyllabus || 'NCERT');
  const [currentPage, setCurrentPage] = useState(1);
  const itemsPerPage = 5;

  // Modals
  const [isModalOpen, setIsModalOpen] = useState(false);
  const [isDeleteConfirmOpen, setIsDeleteConfirmOpen] = useState(false);
  const [selectedTextbook, setSelectedTextbook] = useState(null);

  // Form states
  const [name, setName] = useState('');
  const [code, setCode] = useState('');
  const [classId, setClassId] = useState('');
  const [subject, setSubject] = useState('');
  const [medium, setMedium] = useState('English');
  const [syllabus, setSyllabus] = useState('NCERT');
  const [status, setStatus] = useState('Active');
  const [totalStock, setTotalStock] = useState(0);
  const [oldStock, setOldStock] = useState(0);
  const [rate, setRate] = useState(0);
  
  // Errors state
  const [error, setError] = useState('');

  // Modals actions
  const openAddModal = () => {
    setSelectedTextbook(null);
    setName('');
    setCode('');
    setClassId(classLevels[0]?.name || '');
    setSubject('');
    setMedium('English');
    setSyllabus(fixedSyllabus || 'NCERT');
    setStatus(statuses[0]?.name || 'Active');
    setTotalStock(0);
    setOldStock(0);
    setRate(0);
    setError('');
    setIsModalOpen(true);
  };

  const openEditModal = (tb) => {
    setSelectedTextbook(tb);
    setName(tb.name);
    setCode(tb.code);
    setClassId(tb.classId || classLevels[0]?.name || '');
    setSubject(tb.subject || '');
    setMedium(tb.medium || 'English');
    setSyllabus(tb.syllabus || 'NCERT');
    setStatus(tb.status || statuses[0]?.name || 'Active');
    setTotalStock(tb.totalStock || 0);
    setOldStock(tb.oldStock || 0);
    setRate(tb.rate || 0);
    setError('');
    setIsModalOpen(true);
  };

  // Validate and Save
  const handleSave = (e) => {
    e.preventDefault();
    if (!name.trim() || !code.trim() || !classId || !subject.trim()) {
      setError('Textbook Name, Code, Class Level, and Subject are required.');
      return;
    }

    // Check code uniqueness
    const duplicate = textbooks.find(
      tb => tb.code.toLowerCase() === code.trim().toLowerCase() &&
      (!selectedTextbook || tb.id !== selectedTextbook.id)
    );
    if (duplicate) {
      setError('Textbook Code must be unique.');
      return;
    }

    const payload = {
      name: name.trim(),
      code: code.trim().toUpperCase(),
      classId,
      subject: subject.trim(),
      medium,
      syllabus,
      status,
      totalStock: parseInt(totalStock) || 0,
      oldStock: parseInt(oldStock) || 0,
      rate: parseFloat(rate) || 0.00
    };

    if (selectedTextbook) {
      updateTextbook({ ...payload, id: selectedTextbook.id });
    } else {
      addTextbook(payload);
    }

    setIsModalOpen(false);
  };

  // Delete actions
  const openDeleteConfirm = (tb) => {
    setSelectedTextbook(tb);
    setIsDeleteConfirmOpen(true);
  };

  const handleDelete = () => {
    if (selectedTextbook) {
      deleteTextbook(selectedTextbook.id);
      setIsDeleteConfirmOpen(false);
      setSelectedTextbook(null);
    }
  };

  // Filter items
  const filteredTextbooks = textbooks.filter(tb => {
    const matchesSearch = tb.name.toLowerCase().includes(search.toLowerCase()) ||
                          tb.code.toLowerCase().includes(search.toLowerCase()) ||
                          tb.subject.toLowerCase().includes(search.toLowerCase()) ||
                          (tb.syllabus && tb.syllabus.toLowerCase().includes(search.toLowerCase()));
    const matchesClass = classFilter === 'All' || tb.classId === classFilter;
    const activeSyllabus = fixedSyllabus || syllabusFilter;
    const matchesSyllabus = activeSyllabus === 'All' || tb.syllabus === activeSyllabus;
    return matchesSearch && matchesClass && matchesSyllabus;
  });

  // Pagination Math
  const totalItems = filteredTextbooks.length;
  const totalPages = Math.ceil(totalItems / itemsPerPage);
  const indexOfLastItem = currentPage * itemsPerPage;
  const indexOfFirstItem = indexOfLastItem - itemsPerPage;
  const currentItems = filteredTextbooks.slice(indexOfFirstItem, indexOfLastItem);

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
          <h1>{fixedSyllabus ? `${fixedSyllabus} Textbook Master` : 'Textbook Master'}</h1>
          <p>Define the catalog of {fixedSyllabus ? fixedSyllabus : 'standard'} textbooks distributed to students.</p>
        </div>
        <button className="btn btn-primary" onClick={openAddModal}>
          <Plus size={18} /> Add Textbook
        </button>
      </div>

      {/* Excel Import/Export */}
      <ExcelImportExport
        moduleName={fixedSyllabus ? `${fixedSyllabus} Textbooks` : 'Textbooks'}
        onDownloadTemplate={api.downloadTextbookTemplate}
        onUpload={api.uploadTextbooks}
        onSuccess={refreshData}
      />

      {/* Controls panel */}
      <div className="controls-panel card" style={{ background: '#ffffff', borderRadius: '16px', border: '1px solid var(--border-color)', marginBottom: '24px', display: 'flex', flexDirection: 'column', overflow: 'visible' }}>
        <div style={{ padding: '16px 24px', borderBottom: '1px solid var(--border-color)', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <h4 style={{ fontSize: '1.05rem', fontWeight: '700', margin: 0, display: 'flex', alignItems: 'center', gap: '8px' }}>
            <Settings size={18} style={{ color: 'var(--text-muted)' }} />
            Textbook Directory Filters
          </h4>
        </div>
        
        <div style={{ padding: '20px 24px', display: 'flex', flexWrap: 'wrap', gap: '16px' }}>
          <div className="search-input-wrapper">
            <Search className="search-icon" />
            <input 
              type="text" 
              placeholder="Search textbooks by name, code, or subject..." 
              className="form-control"
              value={search}
              onChange={(e) => { setSearch(e.target.value); setCurrentPage(1); }}
            />
          </div>
          
          <div className="filters-wrapper">
            {!fixedSyllabus && (
              <select 
                className="select-filter"
                value={syllabusFilter}
                onChange={(e) => { setSyllabusFilter(e.target.value); setCurrentPage(1); }}
              >
                <option value="NCERT">NCERT Database</option>
                <option value="Samacheer">Samacheer Database</option>
                <option value="All">Combined View</option>
              </select>
            )}
            <select 
              className="select-filter"
              value={classFilter}
              onChange={(e) => { setClassFilter(e.target.value); setCurrentPage(1); }}
            >
              <option value="All">All Class Levels</option>
              {classLevels.map(cl => (
                <option key={cl.id} value={cl.name}>{cl.name}</option>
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
                <th>Code</th>
                <th>Book Title</th>
                <th>Class Target</th>
                <th>Total Stock</th>
                <th>Old Stock</th>
                <th>Rate</th>
                <th>Subject</th>
                <th>Medium</th>
                <th>Syllabus</th>
                <th>Status</th>
                <th style={{ width: '100px' }}>Actions</th>
              </tr>
            </thead>
            <tbody>
              {currentItems.length === 0 ? (
                <tr>
                  <td colSpan="11">
                    <div className="empty-state">No textbooks found.</div>
                  </td>
                </tr>
              ) : (
                currentItems.map((tb) => (
                  <tr key={tb.id}>
                    <td><code>{tb.code}</code></td>
                    <td><strong>{tb.name}</strong></td>
                    <td>{tb.classId}</td>
                    <td style={{ fontWeight: '700', color: 'var(--primary)' }}>{tb.totalStock || 0}</td>
                    <td style={{ fontWeight: '700', color: '#10b981' }}>{tb.oldStock || 0}</td>
                    <td style={{ fontWeight: '600' }}>{formatCurrency(tb.rate || 0)}</td>
                    <td>{tb.subject}</td>
                    <td>{tb.medium}</td>
                    <td><span style={{ fontWeight: '600', color: tb.syllabus === 'NCERT' ? '#818cf8' : '#34d399' }}>{tb.syllabus}</span></td>
                    <td>
                      <span className={`badge ${tb.status === 'Inactive' ? 'badge-inactive' : 'badge-active'}`}>
                        {tb.status || 'Active'}
                      </span>
                    </td>
                    <td>
                      <div className="actions-cell">
                        <button className="btn-action edit" title="Edit" onClick={() => openEditModal(tb)}>
                          <Edit size={16} />
                        </button>
                        <button className="btn-action delete" title="Delete" onClick={() => openDeleteConfirm(tb)}>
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
              Showing {indexOfFirstItem + 1} to {Math.min(indexOfLastItem, totalItems)} of {totalItems} textbooks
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
              <h2 className="modal-title">{selectedTextbook ? 'Edit Textbook' : 'Add Textbook'}</h2>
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
                  <label className="form-label">Book Code *</label>
                  <input 
                    type="text" 
                    className="form-control" 
                    placeholder="e.g. LKG-ENG-READER"
                    value={code}
                    onChange={(e) => setCode(e.target.value)}
                    required
                  />
                </div>

                <div className="form-group">
                  <label className="form-label">Book Title *</label>
                  <input 
                    type="text" 
                    className="form-control" 
                    placeholder="e.g. English Fun Reader"
                    value={name}
                    onChange={(e) => setName(e.target.value)}
                    required
                  />
                </div>

                <div className="form-group">
                  <label className="form-label">Class Level *</label>
                  <select 
                    className="form-control"
                    value={classId}
                    onChange={(e) => setClassId(e.target.value)}
                    required
                  >
                    {classLevels.map(cl => (
                      <option key={cl.id} value={cl.name}>{cl.name}</option>
                    ))}
                  </select>
                </div>

                <div className="form-group">
                  <label className="form-label">Subject *</label>
                  <input 
                    type="text" 
                    className="form-control" 
                    placeholder="e.g. English, Mathematics, Science"
                    value={subject}
                    onChange={(e) => setSubject(e.target.value)}
                    required
                  />
                </div>

                <div className="form-group">
                  <label className="form-label">Medium</label>
                  <select 
                    className="form-control"
                    value={medium}
                    onChange={(e) => setMedium(e.target.value)}
                  >
                    <option value="English">English</option>
                    <option value="Hindi">Hindi</option>
                    <option value="Regional">Regional</option>
                  </select>
                </div>

                <div className="form-group">
                  <label className="form-label">Syllabus *</label>
                  <select 
                    className="form-control"
                    value={syllabus}
                    onChange={(e) => setSyllabus(e.target.value)}
                    required
                    disabled={Boolean(fixedSyllabus)}
                  >
                    <option value="NCERT">NCERT</option>
                    <option value="Samacheer">Samacheer</option>
                  </select>
                </div>

                <div className="form-group">
                  <label className="form-label">Total Stock *</label>
                  <input 
                    type="number" 
                    className="form-control" 
                    placeholder="e.g. 500"
                    value={totalStock}
                    onChange={(e) => setTotalStock(e.target.value)}
                    min="0"
                    required
                  />
                </div>

                <div className="form-group">
                  <label className="form-label">Old Stock</label>
                  <input 
                    type="number" 
                    className="form-control" 
                    placeholder="e.g. 50"
                    value={oldStock}
                    onChange={(e) => setOldStock(e.target.value)}
                    min="0"
                  />
                </div>

                <div className="form-group">
                  <label className="form-label">Rate (INR) *</label>
                  <input 
                    type="number" 
                    step="0.01"
                    className="form-control" 
                    placeholder="e.g. 80.00"
                    value={rate}
                    onChange={(e) => setRate(e.target.value)}
                    min="0"
                    required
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
                  {selectedTextbook ? 'Update' : 'Save'}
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
                <AlertTriangle size={20} /> Confirm Delete
              </h2>
              <button className="modal-close" onClick={() => setIsDeleteConfirmOpen(false)}>
                <X size={20} />
              </button>
            </div>
            <div className="modal-body">
              <p>Are you sure you want to delete textbook <strong>{selectedTextbook?.name}</strong>?</p>
              <p style={{ marginTop: '8px', fontSize: '0.825rem', color: 'var(--text-muted)' }}>
                This will delete its recorded distribution history across schools.
              </p>
            </div>
            <div className="modal-footer">
              <button type="button" className="btn btn-secondary" onClick={() => setIsDeleteConfirmOpen(false)}>
                Cancel
              </button>
              <button type="button" className="btn btn-rose" onClick={handleDelete}>
                Delete Book
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export default TextbookMaster;