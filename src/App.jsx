import React from 'react';
import { BrowserRouter, Routes, Route, Navigate } from 'react-router-dom';
import { AppProvider } from './context/AppContext';
import { AuthProvider, AuthContext } from './context/AuthContext';
import AdminLayout from './layouts/AdminLayout';

// Pages
import AdminDashboard from './pages/admin/AdminDashboard';
import StudentDashboard from './pages/students/StudentDashboard';
import UniformDashboard from './pages/uniforms/UniformDashboard';
import TextbookDashboard from './pages/textbooks/TextbookDashboard';
import PortalHome from './pages/home/PortalHome';
import ModuleChooser from './pages/home/ModuleChooser';
import RegionManagement from './pages/admin/RegionManagement';
import ZoneManagement from './pages/admin/ZoneManagement';
import SchoolManagement from './pages/admin/SchoolManagement';
import StudentCountCollection from './pages/students/StudentCountCollection';
import UniformItemMaster from './pages/uniforms/UniformItemMaster';
import UniformConfiguration from './pages/uniforms/UniformConfiguration';
import TailoringCostConfig from './pages/uniforms/TailoringCostConfig';
import UniformDistribution from './pages/uniforms/UniformDistribution';
import Reports from './pages/reports/Reports';
import TextbookMaster from './pages/textbooks/TextbookMaster';
import TextbookDistribution from './pages/textbooks/TextbookDistribution';
import TextbookHome from './pages/textbooks/TextbookHome';
import NotebookHome from './pages/notebooks/NotebookHome';
import NotebookDashboard from './pages/notebooks/NotebookDashboard';
import NotebookItemMaster from './pages/notebooks/NotebookItemMaster';
import NotebookConfiguration from './pages/notebooks/NotebookConfiguration';
import NotebookReports from './pages/notebooks/NotebookReports';
import NotebookDistribution from './pages/notebooks/NotebookDistribution';
import GovtAnnexureReport from './pages/reports/GovtAnnexureReport';
import BudgetManagement from './pages/admin/BudgetManagement';
import UserManagement from './pages/admin/UserManagement';
import AcademicYearManagement from './pages/admin/AcademicYearManagement';

import './App.css';

const ProtectedRoute = ({ children }) => {
  const { token, loading } = React.useContext(AuthContext);
  
  if (loading) return <div>Loading...</div>;
  if (!token) return <Navigate to="/" replace />;
  
  return children;
};

function App() {
  return (
    <AuthProvider>
      <AppProvider>
        <BrowserRouter>
          <Routes>
            <Route 
              path="/" 
              element={<PortalHome />} 
            />
            <Route
              path="/portal"
              element={
                <ProtectedRoute>
                  <ModuleChooser />
                </ProtectedRoute>
              }
            />
            <Route 
              path="/admin/dashboard" 
              element={
                <ProtectedRoute>
                  <AdminLayout title="Dashboard Overview">
                    <AdminDashboard />
                  </AdminLayout>
                </ProtectedRoute>
              } 
            />
            <Route 
              path="/admin/academic-years" 
              element={
                <ProtectedRoute>
                  <AdminLayout title="Academic Years">
                    <AcademicYearManagement />
                  </AdminLayout>
                </ProtectedRoute>
              } 
            />
            <Route 
              path="/admin/users" 
              element={
                <ProtectedRoute>
                  <AdminLayout title="User Management">
                    <UserManagement />
                  </AdminLayout>
                </ProtectedRoute>
              } 
            />
          <Route 
            path="/admin/regions" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Region Management">
                <RegionManagement />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/admin/zones" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Zone Management">
                <ZoneManagement />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/admin/schools" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="School Management">
                <SchoolManagement />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/admin/budget" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Budget Management">
                <BudgetManagement />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/admin/annexures" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Government Annexures">
                <GovtAnnexureReport />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/students/dashboard" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Student Enrollment Dashboard" section="students">
                <StudentDashboard />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/students/collection" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Student Counts Collection" section="students">
                <StudentCountCollection />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/uniform/dashboard" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Uniform Dashboard" section="uniform">
                <UniformDashboard />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/uniform/items" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Uniform Item Master" section="uniform">
                <UniformItemMaster />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/uniform/configs" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Uniform Configuration" section="uniform">
                <UniformConfiguration />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/uniform/costs" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Tailoring Cost Configuration" section="uniform">
                <TailoringCostConfig />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/uniform/distribution" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Uniform Distribution Registry" section="uniform">
                <UniformDistribution />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/uniform/reports" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Uniform Reports" section="uniform">
                <Reports fixedSubReport="uniform" />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/textbooks" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Textbook Database" section="textbooks">
                <TextbookHome />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/textbooks/ncert/dashboard" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="NCERT Dashboard" section="textbooks">
                <TextbookDashboard syllabus="NCERT" />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/textbooks/ncert/master" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="NCERT Textbook Master" section="textbooks">
                <TextbookMaster fixedSyllabus="NCERT" />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/textbooks/ncert/distribution" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="NCERT Distribution Registry" section="textbooks">
                <TextbookDistribution fixedSyllabus="NCERT" />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/textbooks/ncert/reports" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="NCERT Textbook Reports" section="textbooks">
                <Reports fixedSubReport="textbooks" fixedSyllabus="NCERT" />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/textbooks/samacheer/dashboard" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Samacheer Dashboard" section="textbooks">
                <TextbookDashboard syllabus="Samacheer" />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/textbooks/samacheer/master" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Samacheer Textbook Master" section="textbooks">
                <TextbookMaster fixedSyllabus="Samacheer" />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/textbooks/samacheer/distribution" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Samacheer Distribution Registry" section="textbooks">
                <TextbookDistribution fixedSyllabus="Samacheer" />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route 
            path="/textbooks/samacheer/reports" 
            element={
              <ProtectedRoute>
                  <AdminLayout title="Samacheer Textbook Reports" section="textbooks">
                <Reports fixedSubReport="textbooks" fixedSyllabus="Samacheer" />
              </AdminLayout>
                </ProtectedRoute>
            } 
          />
          <Route path="/regions" element={<Navigate to="/admin/regions" replace />} />
          <Route path="/zones" element={<Navigate to="/admin/zones" replace />} />
          <Route path="/schools" element={<Navigate to="/admin/schools" replace />} />
          <Route path="/admin/students" element={<Navigate to="/students/collection" replace />} />
          <Route path="/students" element={<Navigate to="/students/dashboard" replace />} />
          <Route path="/items" element={<Navigate to="/uniform/items" replace />} />
          <Route path="/configs" element={<Navigate to="/uniform/configs" replace />} />
          <Route path="/costs" element={<Navigate to="/uniform/costs" replace />} />
          <Route path="/reports" element={<Navigate to="/uniform/reports" replace />} />
          <Route path="/textbooks-dist" element={<Navigate to="/textbooks/ncert/distribution" replace />} />

          {/* ── Notebooks ──────────────────────────────── */}
          <Route
            path="/notebooks"
            element={
              <ProtectedRoute>
                  <AdminLayout title="Notebook Management" section="notebooks">
                <NotebookHome />
              </AdminLayout>
                </ProtectedRoute>
            }
          />
          <Route
            path="/notebooks/ncert/dashboard"
            element={
              <ProtectedRoute>
                  <AdminLayout title="NCERT Notebook Dashboard" section="notebooks">
                <NotebookDashboard curriculum="NCERT" />
              </AdminLayout>
                </ProtectedRoute>
            }
          />
          <Route
            path="/notebooks/ncert/items"
            element={
              <ProtectedRoute>
                  <AdminLayout title="NCERT Notebook Item Master" section="notebooks">
                <NotebookItemMaster fixedCurriculum="NCERT" />
              </AdminLayout>
                </ProtectedRoute>
            }
          />
          <Route
            path="/notebooks/ncert/configs"
            element={
              <ProtectedRoute>
                  <AdminLayout title="NCERT Notebook Configuration" section="notebooks">
                <NotebookConfiguration fixedCurriculum="NCERT" />
              </AdminLayout>
                </ProtectedRoute>
            }
          />
          <Route
            path="/notebooks/ncert/distribution"
            element={
              <ProtectedRoute>
                  <AdminLayout title="NCERT Notebook Distribution Registry" section="notebooks">
                <NotebookDistribution curriculum="NCERT" />
              </AdminLayout>
                </ProtectedRoute>
            }
          />
          <Route
            path="/notebooks/ncert/reports"
            element={
              <ProtectedRoute>
                  <AdminLayout title="NCERT Notebook Reports" section="notebooks">
                <NotebookReports curriculum="NCERT" />
              </AdminLayout>
                </ProtectedRoute>
            }
          />
          <Route
            path="/notebooks/samacheer/dashboard"
            element={
              <ProtectedRoute>
                  <AdminLayout title="Samacheer Notebook Dashboard" section="notebooks">
                <NotebookDashboard curriculum="SAMACHEER" />
              </AdminLayout>
                </ProtectedRoute>
            }
          />
          <Route
            path="/notebooks/samacheer/items"
            element={
              <ProtectedRoute>
                  <AdminLayout title="Samacheer Notebook Item Master" section="notebooks">
                <NotebookItemMaster fixedCurriculum="SAMACHEER" />
              </AdminLayout>
                </ProtectedRoute>
            }
          />
          <Route
            path="/notebooks/samacheer/configs"
            element={
              <ProtectedRoute>
                  <AdminLayout title="Samacheer Notebook Configuration" section="notebooks">
                <NotebookConfiguration fixedCurriculum="SAMACHEER" />
              </AdminLayout>
                </ProtectedRoute>
            }
          />
          <Route
            path="/notebooks/samacheer/distribution"
            element={
              <ProtectedRoute>
                  <AdminLayout title="Samacheer Notebook Distribution Registry" section="notebooks">
                <NotebookDistribution curriculum="SAMACHEER" />
              </AdminLayout>
                </ProtectedRoute>
            }
          />
          <Route
            path="/notebooks/samacheer/reports"
            element={
              <ProtectedRoute>
                  <AdminLayout title="Samacheer Notebook Reports" section="notebooks">
                <NotebookReports curriculum="SAMACHEER" />
              </AdminLayout>
                </ProtectedRoute>
            }
          />
          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>
      </BrowserRouter>
    </AppProvider>
    </AuthProvider>
  );
}

export default App;
