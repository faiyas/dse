import React, { useContext, useState } from 'react';
import { AppContext } from '../../context/AppContext';
import { Coins, Save, Shirt, BookOpen, BookMarked, CheckCircle } from 'lucide-react';
import { formatCurrency } from '../../utils/calculations';

const BudgetManagement = () => {
  const { allocatedBudgets, saveAllocatedBudgets } = useContext(AppContext);
  const [localBudgets, setLocalBudgets] = useState({ ...allocatedBudgets });
  const [isSaved, setIsSaved] = useState(false);

  React.useEffect(() => {
    setLocalBudgets({ ...allocatedBudgets });
  }, [allocatedBudgets]);

  const handleInputChange = (field, value) => {
    setLocalBudgets(prev => ({
      ...prev,
      [field]: Number(value) || 0
    }));
    setIsSaved(false);
  };

  const handleSave = async () => {
    try {
      await saveAllocatedBudgets(localBudgets);
      setIsSaved(true);
      setTimeout(() => setIsSaved(false), 3000);
    } catch (e) {
      alert("Failed to save budget allocations");
    }
  };

  return (
    <div className="page-container">
      <style>{`
        .budget-grid {
          display: grid;
          grid-template-columns: repeat(auto-fit, minmax(320px, 1fr));
          gap: 24px;
          margin-bottom: 40px;
        }
        .budget-row {
          display: flex;
          flex-direction: column;
          justify-content: space-between;
          align-items: flex-start;
          padding: 24px;
          background: #ffffff;
          border-radius: 12px;
          border: 1px solid rgba(226, 232, 240, 0.8);
          box-shadow: 0 1px 3px rgba(0,0,0,0.05);
          transition: all 0.2s ease;
          position: relative;
          overflow: hidden;
          height: 100%;
        }
        .budget-row::before {
          content: '';
          position: absolute;
          left: 0;
          top: 0;
          bottom: 0;
          width: 4px;
          background: rgba(226, 232, 240, 0.8);
          transition: all 0.2s ease;
        }
        .budget-row:hover {
          transform: translateY(-2px);
          box-shadow: 0 4px 12px rgba(0,0,0,0.05);
          border-color: #cbd5e1;
        }
        .budget-row.primary:hover::before { background: var(--primary); }
        .budget-row.teal:hover::before { background: var(--accent-teal); }
        .budget-row.amber:hover::before { background: var(--accent-amber); }
        
        .budget-input-wrapper {
          position: relative;
          display: flex;
          align-items: center;
          width: 100%;
        }
        .budget-input-wrapper span {
          position: absolute;
          left: 16px;
          font-weight: 600;
          color: var(--text-muted);
          font-size: 1rem;
        }
        .budget-input {
          padding: 12px 16px 12px 36px;
          width: 100%;
          border-radius: 8px;
          border: 1px solid rgba(226, 232, 240, 0.8);
          background: #f8fafc;
          font-size: 1.05rem;
          font-weight: 600;
          color: var(--text-main);
          text-align: right;
          transition: all 0.2s ease;
        }
        .budget-input:focus {
          outline: none;
          background: #ffffff;
          border-color: var(--primary);
          box-shadow: 0 0 0 3px rgba(79, 70, 229, 0.1);
        }
        .budget-icon {
          width: 48px;
          height: 48px;
          border-radius: 10px;
          display: flex;
          align-items: center;
          justify-content: center;
          margin-bottom: 16px;
        }
        .budget-icon.primary { background: rgba(79, 70, 229, 0.08); color: var(--primary); }
        .budget-icon.teal { background: rgba(13, 148, 136, 0.08); color: var(--accent-teal); }
        .budget-icon.amber { background: rgba(217, 119, 6, 0.08); color: var(--accent-amber); }
      `}</style>
      <div className="page-header">
        <div className="page-title-group">
          <h1>Global Budget Management</h1>
          <p>Strategically allocate overall procurement funds across various schemes</p>
        </div>
      </div>

      <div className="card">
        <h2 style={{ fontSize: '1.25rem', fontWeight: '700', marginBottom: '24px', display: 'flex', alignItems: 'center', gap: '12px', color: 'var(--text-main)' }}>
          <div style={{ background: 'rgba(79, 70, 229, 0.1)', color: 'var(--primary)', padding: '8px', borderRadius: '8px', display: 'flex' }}>
            <Coins size={20} />
          </div>
          Scheme Budget Allocations
        </h2>
        
        <div className="budget-grid">
          {/* Cloth Budget */}
          <div className="budget-row primary">
            <div style={{ display: 'flex', alignItems: 'center', gap: '16px', marginBottom: '24px' }}>
              <div className="budget-icon primary"><Shirt size={26} /></div>
              <div>
                <div style={{ fontWeight: '700', fontSize: '1.15rem', color: '#1e293b' }}>Cloth Budget</div>
                <div style={{ fontSize: '0.85rem', color: 'var(--text-muted)', marginTop: '4px' }}>Overall allotted budget for uniform cloth</div>
              </div>
            </div>
            <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'flex-end', gap: '8px', width: '100%' }}>
              <div className="budget-input-wrapper">
                <span>₹</span>
                <input 
                  type="number" 
                  value={localBudgets.clothBudget} 
                  onChange={e => handleInputChange('clothBudget', e.target.value)}
                  className="budget-input" 
                />
              </div>
              <span style={{ fontSize: '0.85rem', color: 'var(--primary)', fontWeight: '700' }}>Formatted: {formatCurrency(localBudgets.clothBudget)}</span>
            </div>
          </div>

          {/* Stitching Fund */}
          <div className="budget-row primary">
            <div style={{ display: 'flex', alignItems: 'center', gap: '16px', marginBottom: '24px' }}>
              <div className="budget-icon primary"><Shirt size={26} /></div>
              <div>
                <div style={{ fontWeight: '700', fontSize: '1.15rem', color: '#1e293b' }}>Stitching Fund</div>
                <div style={{ fontSize: '0.85rem', color: 'var(--text-muted)', marginTop: '4px' }}>Overall allotted budget for tailoring/stitching</div>
              </div>
            </div>
            <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'flex-end', gap: '8px', width: '100%' }}>
              <div className="budget-input-wrapper">
                <span>₹</span>
                <input 
                  type="number" 
                  value={localBudgets.stitchingBudget} 
                  onChange={e => handleInputChange('stitchingBudget', e.target.value)}
                  className="budget-input" 
                />
              </div>
              <span style={{ fontSize: '0.85rem', color: 'var(--primary)', fontWeight: '700' }}>Formatted: {formatCurrency(localBudgets.stitchingBudget)}</span>
            </div>
          </div>

          {/* NCERT Books */}
          <div className="budget-row teal">
            <div style={{ display: 'flex', alignItems: 'center', gap: '16px', marginBottom: '24px' }}>
              <div className="budget-icon teal"><BookOpen size={26} /></div>
              <div>
                <div style={{ fontWeight: '700', fontSize: '1.15rem', color: '#1e293b' }}>NCERT Textbooks</div>
                <div style={{ fontSize: '0.85rem', color: 'var(--text-muted)', marginTop: '4px' }}>Overall allotted budget for NCERT syllabus</div>
              </div>
            </div>
            <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'flex-end', gap: '8px', width: '100%' }}>
              <div className="budget-input-wrapper">
                <span>₹</span>
                <input 
                  type="number" 
                  value={localBudgets.ncertBooks} 
                  onChange={e => handleInputChange('ncertBooks', e.target.value)}
                  className="budget-input" 
                />
              </div>
              <span style={{ fontSize: '0.85rem', color: 'var(--accent-teal)', fontWeight: '700' }}>Formatted: {formatCurrency(localBudgets.ncertBooks)}</span>
            </div>
          </div>

          {/* Samacheer Books */}
          <div className="budget-row teal">
            <div style={{ display: 'flex', alignItems: 'center', gap: '16px', marginBottom: '24px' }}>
              <div className="budget-icon teal"><BookOpen size={26} /></div>
              <div>
                <div style={{ fontWeight: '700', fontSize: '1.15rem', color: '#1e293b' }}>Samacheer Kalvi Textbooks</div>
                <div style={{ fontSize: '0.85rem', color: 'var(--text-muted)', marginTop: '4px' }}>Overall allotted budget for Samacheer syllabus</div>
              </div>
            </div>
            <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'flex-end', gap: '8px', width: '100%' }}>
              <div className="budget-input-wrapper">
                <span>₹</span>
                <input 
                  type="number" 
                  value={localBudgets.samacheerBooks} 
                  onChange={e => handleInputChange('samacheerBooks', e.target.value)}
                  className="budget-input" 
                />
              </div>
              <span style={{ fontSize: '0.85rem', color: 'var(--accent-teal)', fontWeight: '700' }}>Formatted: {formatCurrency(localBudgets.samacheerBooks)}</span>
            </div>
          </div>

          {/* NCERT Notes */}
          <div className="budget-row amber">
            <div style={{ display: 'flex', alignItems: 'center', gap: '16px', marginBottom: '24px' }}>
              <div className="budget-icon amber"><BookMarked size={26} /></div>
              <div>
                <div style={{ fontWeight: '700', fontSize: '1.15rem', color: '#1e293b' }}>Cursive Notebooks</div>
                <div style={{ fontSize: '0.85rem', color: 'var(--text-muted)', marginTop: '4px' }}>Overall allotted budget for Cursive notebooks</div>
              </div>
            </div>
            <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'flex-end', gap: '8px', width: '100%' }}>
              <div className="budget-input-wrapper">
                <span>₹</span>
                <input 
                  type="number" 
                  value={localBudgets.ncertNotes} 
                  onChange={e => handleInputChange('ncertNotes', e.target.value)}
                  className="budget-input" 
                />
              </div>
              <span style={{ fontSize: '0.85rem', color: 'var(--accent-amber)', fontWeight: '700' }}>Formatted: {formatCurrency(localBudgets.ncertNotes)}</span>
            </div>
          </div>

          {/* Samacheer Notes */}
          <div className="budget-row amber">
            <div style={{ display: 'flex', alignItems: 'center', gap: '16px', marginBottom: '24px' }}>
              <div className="budget-icon amber"><BookMarked size={26} /></div>
              <div>
                <div style={{ fontWeight: '700', fontSize: '1.15rem', color: '#1e293b' }}>Exercise Notebooks</div>
                <div style={{ fontSize: '0.85rem', color: 'var(--text-muted)', marginTop: '4px' }}>Overall allotted budget for Exercise notebooks</div>
              </div>
            </div>
            <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'flex-end', gap: '8px', width: '100%' }}>
              <div className="budget-input-wrapper">
                <span>₹</span>
                <input 
                  type="number" 
                  value={localBudgets.samacheerNotes} 
                  onChange={e => handleInputChange('samacheerNotes', e.target.value)}
                  className="budget-input" 
                />
              </div>
              <span style={{ fontSize: '0.85rem', color: 'var(--accent-amber)', fontWeight: '700' }}>Formatted: {formatCurrency(localBudgets.samacheerNotes)}</span>
            </div>
          </div>
        </div>

        <div style={{ display: 'flex', justifyContent: 'flex-end', alignItems: 'center', gap: '20px', borderTop: '2px dashed rgba(226, 232, 240, 0.8)', paddingTop: '32px' }}>
          {isSaved && <div style={{ background: 'rgba(16, 185, 129, 0.1)', padding: '8px 16px', borderRadius: '12px', color: '#10b981', display: 'flex', alignItems: 'center', gap: '8px', fontWeight: '700', fontSize: '0.95rem', animation: 'modalEnter 0.3s ease' }}><CheckCircle size={18} /> Saved Successfully</div>}
          <button className="btn btn-primary" onClick={handleSave} style={{ padding: '14px 28px', fontSize: '1rem', borderRadius: '14px' }}>
            <Save size={20} /> Save Allocations
          </button>
        </div>
      </div>
    </div>
  );
};

export default BudgetManagement;
