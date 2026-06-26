import React from 'react';
import { BrowserRouter, Routes, Route, Navigate } from 'react-router-dom';
import { AppProvider } from './context/AppContext';
import AdminLayout from './layouts/AdminLayout';

// Pages
import Dashboard from './pages/Dashboard';
import PortalHome from './pages/PortalHome';
import RegionManagement from './pages/RegionManagement';
import ZoneManagement from './pages/ZoneManagement';
import SchoolManagement from './pages/SchoolManagement';
import StudentCountCollection from './pages/StudentCountCollection';
import UniformItemMaster from './pages/UniformItemMaster';
import UniformConfiguration from './pages/UniformConfiguration';
import TailoringCostConfig from './pages/TailoringCostConfig';
import Reports from './pages/Reports';
import TextbookMaster from './pages/TextbookMaster';
import TextbookDistribution from './pages/TextbookDistribution';
import TextbookHome from './pages/TextbookHome';
import NotebookHome from './pages/NotebookHome';
import NotebookDashboard from './pages/NotebookDashboard';
import NotebookItemMaster from './pages/NotebookItemMaster';
import NotebookConfiguration from './pages/NotebookConfiguration';
import NotebookReports from './pages/NotebookReports';
import GovtAnnexureReport from './pages/GovtAnnexureReport';
import BudgetManagement from './pages/BudgetManagement';

import './App.css';

function App() {
  return (
    <AppProvider>
      <BrowserRouter>
        <Routes>
          <Route 
            path="/" 
            element={<PortalHome />} 
          />
          <Route 
            path="/admin/dashboard" 
            element={
              <AdminLayout title="Dashboard Overview">
                <Dashboard />
              </AdminLayout>
            } 
          />
          <Route 
            path="/admin/regions" 
            element={
              <AdminLayout title="Region Management">
                <RegionManagement />
              </AdminLayout>
            } 
          />
          <Route 
            path="/admin/zones" 
            element={
              <AdminLayout title="Zone Management">
                <ZoneManagement />
              </AdminLayout>
            } 
          />
          <Route 
            path="/admin/schools" 
            element={
              <AdminLayout title="School Management">
                <SchoolManagement />
              </AdminLayout>
            } 
          />
          <Route 
            path="/admin/budget" 
            element={
              <AdminLayout title="Budget Management">
                <BudgetManagement />
              </AdminLayout>
            } 
          />
          <Route 
            path="/admin/annexures" 
            element={
              <AdminLayout title="Government Annexures">
                <GovtAnnexureReport />
              </AdminLayout>
            } 
          />
          <Route 
            path="/students/dashboard" 
            element={
              <AdminLayout title="Student Enrollment Dashboard" section="students">
                <Dashboard type="students" />
              </AdminLayout>
            } 
          />
          <Route 
            path="/students/collection" 
            element={
              <AdminLayout title="Student Counts Collection" section="students">
                <StudentCountCollection />
              </AdminLayout>
            } 
          />
          <Route 
            path="/uniform/dashboard" 
            element={
              <AdminLayout title="Uniform Dashboard" section="uniform">
                <Dashboard type="uniform" />
              </AdminLayout>
            } 
          />
          <Route 
            path="/uniform/items" 
            element={
              <AdminLayout title="Uniform Item Master" section="uniform">
                <UniformItemMaster />
              </AdminLayout>
            } 
          />
          <Route 
            path="/uniform/configs" 
            element={
              <AdminLayout title="Uniform Configuration" section="uniform">
                <UniformConfiguration />
              </AdminLayout>
            } 
          />
          <Route 
            path="/uniform/costs" 
            element={
              <AdminLayout title="Tailoring Cost Configuration" section="uniform">
                <TailoringCostConfig />
              </AdminLayout>
            } 
          />
          <Route 
            path="/uniform/reports" 
            element={
              <AdminLayout title="Uniform Reports" section="uniform">
                <Reports fixedSubReport="uniform" />
              </AdminLayout>
            } 
          />
          <Route 
            path="/textbooks" 
            element={
              <AdminLayout title="Textbook Database" section="textbooks">
                <TextbookHome />
              </AdminLayout>
            } 
          />
          <Route 
            path="/textbooks/ncert/dashboard" 
            element={
              <AdminLayout title="NCERT Dashboard" section="textbooks">
                <Dashboard type="ncert" />
              </AdminLayout>
            } 
          />
          <Route 
            path="/textbooks/ncert/master" 
            element={
              <AdminLayout title="NCERT Textbook Master" section="textbooks">
                <TextbookMaster fixedSyllabus="NCERT" />
              </AdminLayout>
            } 
          />
          <Route 
            path="/textbooks/ncert/distribution" 
            element={
              <AdminLayout title="NCERT Distribution Registry" section="textbooks">
                <TextbookDistribution fixedSyllabus="NCERT" />
              </AdminLayout>
            } 
          />
          <Route 
            path="/textbooks/ncert/reports" 
            element={
              <AdminLayout title="NCERT Textbook Reports" section="textbooks">
                <Reports fixedSubReport="textbooks" fixedSyllabus="NCERT" />
              </AdminLayout>
            } 
          />
          <Route 
            path="/textbooks/samacheer/dashboard" 
            element={
              <AdminLayout title="Samacheer Dashboard" section="textbooks">
                <Dashboard type="samacheer" />
              </AdminLayout>
            } 
          />
          <Route 
            path="/textbooks/samacheer/master" 
            element={
              <AdminLayout title="Samacheer Textbook Master" section="textbooks">
                <TextbookMaster fixedSyllabus="Samacheer" />
              </AdminLayout>
            } 
          />
          <Route 
            path="/textbooks/samacheer/distribution" 
            element={
              <AdminLayout title="Samacheer Distribution Registry" section="textbooks">
                <TextbookDistribution fixedSyllabus="Samacheer" />
              </AdminLayout>
            } 
          />
          <Route 
            path="/textbooks/samacheer/reports" 
            element={
              <AdminLayout title="Samacheer Textbook Reports" section="textbooks">
                <Reports fixedSubReport="textbooks" fixedSyllabus="Samacheer" />
              </AdminLayout>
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
              <AdminLayout title="Notebook Management" section="notebooks">
                <NotebookHome />
              </AdminLayout>
            }
          />
          <Route
            path="/notebooks/ncert/dashboard"
            element={
              <AdminLayout title="NCERT Notebook Dashboard" section="notebooks">
                <NotebookDashboard curriculum="NCERT" />
              </AdminLayout>
            }
          />
          <Route
            path="/notebooks/ncert/items"
            element={
              <AdminLayout title="NCERT Notebook Item Master" section="notebooks">
                <NotebookItemMaster fixedCurriculum="NCERT" />
              </AdminLayout>
            }
          />
          <Route
            path="/notebooks/ncert/configs"
            element={
              <AdminLayout title="NCERT Notebook Configuration" section="notebooks">
                <NotebookConfiguration fixedCurriculum="NCERT" />
              </AdminLayout>
            }
          />
          <Route
            path="/notebooks/ncert/reports"
            element={
              <AdminLayout title="NCERT Notebook Reports" section="notebooks">
                <NotebookReports curriculum="NCERT" />
              </AdminLayout>
            }
          />
          <Route
            path="/notebooks/samacheer/dashboard"
            element={
              <AdminLayout title="Samacheer Notebook Dashboard" section="notebooks">
                <NotebookDashboard curriculum="SAMACHEER" />
              </AdminLayout>
            }
          />
          <Route
            path="/notebooks/samacheer/items"
            element={
              <AdminLayout title="Samacheer Notebook Item Master" section="notebooks">
                <NotebookItemMaster fixedCurriculum="SAMACHEER" />
              </AdminLayout>
            }
          />
          <Route
            path="/notebooks/samacheer/configs"
            element={
              <AdminLayout title="Samacheer Notebook Configuration" section="notebooks">
                <NotebookConfiguration fixedCurriculum="SAMACHEER" />
              </AdminLayout>
            }
          />
          <Route
            path="/notebooks/samacheer/reports"
            element={
              <AdminLayout title="Samacheer Notebook Reports" section="notebooks">
                <NotebookReports curriculum="SAMACHEER" />
              </AdminLayout>
            }
          />
        </Routes>
      </BrowserRouter>
    </AppProvider>
  );
}

export default App;
