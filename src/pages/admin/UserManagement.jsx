import React, { useState, useEffect } from 'react';
import { api } from '../../services/endpoints';
import { Users, UserPlus, Trash2, Mail, Shield } from 'lucide-react';

const UserManagement = () => {
  const [users, setUsers] = useState([]);
  const [loading, setLoading] = useState(true);
  const [isModalOpen, setIsModalOpen] = useState(false);
  
  const [formData, setFormData] = useState({
    username: '',
    password: '',
    email: '',
    is_staff: true,
    is_superuser: false,
  });

  const fetchUsers = async () => {
    try {
      setLoading(true);
      const data = await api.fetchUsers();
      setUsers(data || []);
    } catch (e) {
      console.error(e);
      alert('Failed to fetch users');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchUsers();
  }, []);

  const handleCreateUser = async (e) => {
    e.preventDefault();
    try {
      await api.createUser(formData);
      setIsModalOpen(false);
      setFormData({ username: '', password: '', email: '', is_staff: true, is_superuser: false });
      fetchUsers();
    } catch (e) {
      alert(`Failed to create user: ${e.message}`);
    }
  };

  const handleDeleteUser = async (id) => {
    if (!window.confirm('Are you sure you want to delete this user?')) return;
    try {
      await api.deleteUser(id);
      fetchUsers();
    } catch (e) {
      alert('Failed to delete user');
    }
  };

  return (
    <div className="page-container">
      <div className="page-header">
        <div className="page-title-group">
          <h1>User Management</h1>
          <p>Create and manage administrator accounts and portal access</p>
        </div>
        <div className="header-actions">
          <button className="btn btn-primary" onClick={() => setIsModalOpen(true)}>
            <UserPlus size={18} />
            Add New User
          </button>
        </div>
      </div>

      <div className="card">
        <div style={{ overflowX: 'auto' }}>
          <table className="data-table">
            <thead>
              <tr>
                <th>USERNAME</th>
                <th>EMAIL</th>
                <th>ROLE</th>
                <th>JOINED</th>
                <th>ACTIONS</th>
              </tr>
            </thead>
            <tbody>
              {loading ? (
                <tr><td colSpan="5" style={{ textAlign: 'center', padding: '32px' }}>Loading users...</td></tr>
              ) : users.length === 0 ? (
                <tr><td colSpan="5" style={{ textAlign: 'center', padding: '32px' }}>No users found</td></tr>
              ) : (
                users.map(user => (
                  <tr key={user.id}>
                    <td>
                      <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
                        <div style={{ background: 'rgba(79, 70, 229, 0.1)', padding: '8px', borderRadius: '50%', color: 'var(--primary)' }}>
                          <Users size={18} />
                        </div>
                        <span style={{ fontWeight: '600', color: '#1e293b' }}>{user.username}</span>
                      </div>
                    </td>
                    <td>
                      {user.email ? (
                        <div style={{ display: 'flex', alignItems: 'center', gap: '8px', color: 'var(--text-muted)' }}>
                          <Mail size={14} /> {user.email}
                        </div>
                      ) : (
                        <span style={{ color: 'var(--text-muted)', fontStyle: 'italic' }}>No email provided</span>
                      )}
                    </td>
                    <td>
                      {user.is_superuser ? (
                        <span className="badge amber"><Shield size={12} style={{ marginRight: '4px' }}/> Superadmin</span>
                      ) : user.is_staff ? (
                        <span className="badge primary">Staff Admin</span>
                      ) : (
                        <span className="badge gray">User</span>
                      )}
                    </td>
                    <td style={{ color: 'var(--text-muted)' }}>
                      {new Date(user.date_joined).toLocaleDateString()}
                    </td>
                    <td>
                      {!user.is_superuser && (
                        <button 
                          onClick={() => handleDeleteUser(user.id)}
                          style={{ background: 'rgba(239, 68, 68, 0.1)', color: '#ef4444', border: 'none', padding: '8px', borderRadius: '8px', cursor: 'pointer' }}
                          title="Delete User"
                        >
                          <Trash2 size={16} />
                        </button>
                      )}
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
          <div className="modal-content" style={{ maxWidth: '500px' }}>
            <div className="modal-header">
              <h2>Create New User</h2>
              <button className="modal-close" onClick={() => setIsModalOpen(false)}>×</button>
            </div>
            <form onSubmit={handleCreateUser} className="modal-body">
              <div className="form-group">
                <label>Username *</label>
                <input 
                  type="text" 
                  className="form-control" 
                  value={formData.username} 
                  onChange={e => setFormData({...formData, username: e.target.value})}
                  required 
                />
              </div>
              
              <div className="form-group">
                <label>Password *</label>
                <input 
                  type="password" 
                  className="form-control" 
                  value={formData.password} 
                  onChange={e => setFormData({...formData, password: e.target.value})}
                  required 
                />
              </div>

              <div className="form-group">
                <label>Email Address</label>
                <input 
                  type="email" 
                  className="form-control" 
                  value={formData.email} 
                  onChange={e => setFormData({...formData, email: e.target.value})}
                />
              </div>

              <div className="form-group" style={{ display: 'flex', gap: '16px', marginTop: '16px' }}>
                <label style={{ display: 'flex', alignItems: 'center', gap: '8px', cursor: 'pointer' }}>
                  <input 
                    type="checkbox" 
                    checked={formData.is_staff} 
                    onChange={e => setFormData({...formData, is_staff: e.target.checked})}
                  />
                  Staff Admin Access
                </label>
                <label style={{ display: 'flex', alignItems: 'center', gap: '8px', cursor: 'pointer' }}>
                  <input 
                    type="checkbox" 
                    checked={formData.is_superuser} 
                    onChange={e => setFormData({...formData, is_superuser: e.target.checked})}
                  />
                  Superuser Access
                </label>
              </div>

              <div className="modal-footer" style={{ marginTop: '24px' }}>
                <button type="button" className="btn btn-secondary" onClick={() => setIsModalOpen(false)}>Cancel</button>
                <button type="submit" className="btn btn-primary">Create User</button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};

export default UserManagement;
