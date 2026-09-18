const BASE_URL = import.meta.env.VITE_API_URL || 'http://127.0.0.1:8000/api/';

// Helper to make API requests with JSON parsing and error handling
let isAuthFailing = false;

window.addEventListener('auth-failed', () => {
  isAuthFailing = true;
  // Reset flag after a while so they can log back in
  setTimeout(() => { isAuthFailing = false; }, 2000);
});

async function apiRequest(endpoint, options = {}) {
  // If we already know auth failed, just silently reject to avoid console spam
  if (isAuthFailing) {
    return Promise.reject(new Error("Authentication credentials were not provided."));
  }

  const url = `${BASE_URL}${endpoint}`;
  const token = localStorage.getItem('token');
  const headers = {
    'Content-Type': 'application/json',
    ...(token && { 'Authorization': `Token ${token}` }),
    ...options.headers,
  };

  const config = {
    ...options,
    headers,
  };

  try {
    const response = await fetch(url, config);

    if (response.status === 204) {
      return null;
    }

    const data = await response.json();

    if (!response.ok) {
      if (response.status === 401) {
        if (!isAuthFailing) {
           window.dispatchEvent(new Event('auth-failed'));
        }
      }
      throw new Error(data.detail || `HTTP Error: ${response.status}`);
    }

    // Auto-paginated traversal
    if (data && typeof data === 'object' && 'results' in data && 'next' in data) {
      let combinedResults = [...data.results];
      let nextUrl = data.next;
      while (nextUrl) {
        const nextResponse = await fetch(nextUrl, config);
        if (!nextResponse.ok) {
          console.warn(`HTTP Error: ${nextResponse.status} during pagination fetch. Breaking loop.`);
          break;
        }
        const nextData = await nextResponse.json();
        combinedResults = [...combinedResults, ...nextData.results];
        nextUrl = nextData.next;
      }
      return combinedResults;
    }

    return data;
  } catch (error) {
    if (!isAuthFailing) {
      console.error(`API Error on ${endpoint}:`, error);
    }
    throw error;
  }
}

// Helper for file downloads
async function downloadFile(endpoint, filename, params = null) {
  let url = `${BASE_URL}${endpoint}`;

  if (params) {
    const qs = params.toString();
    if (qs) url += '?' + qs;
  }
  const token = localStorage.getItem('token');
  const headers = {
    ...(token && { 'Authorization': `Token ${token}` }),
  };

  try {
    const response = await fetch(url, {
      headers
    });
    if (!response.ok) {
      if (response.status === 401) {
        window.dispatchEvent(new Event('auth-failed'));
      }
      throw new Error(`HTTP Error: ${response.status}`);
    }
    const blob = await response.blob();
    const downloadUrl = window.URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = downloadUrl;
    link.download = filename;
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
    window.URL.revokeObjectURL(downloadUrl);
  } catch (error) {
    console.error(`Download Error on ${endpoint}:`, error);
    throw error;
  }
}

// Helper for file uploads
async function uploadFile(endpoint, file) {
  const url = `${BASE_URL}${endpoint}`;
  const formData = new FormData();
  formData.append('file', file);
  const token = localStorage.getItem('token');
  const headers = {
    ...(token && { 'Authorization': `Token ${token}` }),
  };

  try {
    const response = await fetch(url, {
      method: 'POST',
      headers,
      body: formData,
    });
    
    const data = await response.json();
    
    if (!response.ok) {
      if (data && data.status === 'validation_failed') {
        return data; // Return validation payload for UI to handle gracefully
      }
      throw new Error(data.error || `HTTP Error: ${response.status}`);
    }
    
    return data;
  } catch (error) {
    console.error(`Upload Error on ${endpoint}:`, error);
    throw error;
  }
}

export const api = {
  // Dynamic Core Choice Fields
  fetchClassLevels: () => apiRequest('class-levels/'),
  fetchGenders: () => apiRequest('genders/'),
  fetchStatuses: () => apiRequest('statuses/'),

  // Regions
  fetchRegions: () => apiRequest('regions/'),
  createRegion: (data) => apiRequest('regions/', { method: 'POST', body: JSON.stringify(data) }),
  updateRegion: (data) => apiRequest(`regions/${data.id}/`, { method: 'PUT', body: JSON.stringify(data) }),
  deleteRegion: (id) => apiRequest(`regions/${id}/`, { method: 'DELETE' }),

  // Zones
  fetchZones: () => apiRequest('zones/'),
  createZone: (data) => apiRequest('zones/', { method: 'POST', body: JSON.stringify(data) }),
  updateZone: (data) => apiRequest(`zones/${data.id}/`, { method: 'PUT', body: JSON.stringify(data) }),
  deleteZone: (id) => apiRequest(`zones/${id}/`, { method: 'DELETE' }),

  // Schools
  fetchSchools: () => apiRequest('schools/'),
  createSchool: (data) => apiRequest('schools/', { method: 'POST', body: JSON.stringify(data) }),
  updateSchool: (data) => apiRequest(`schools/${data.id}/`, { method: 'PUT', body: JSON.stringify(data) }),
  deleteSchool: (id) => apiRequest(`schools/${id}/`, { method: 'DELETE' }),

  // Caste Categories
  fetchCastes: () => apiRequest('castes/'),

  // Uniform Items
  fetchItems: () => apiRequest('items/'),
  createItem: (data) => apiRequest('items/', { method: 'POST', body: JSON.stringify(data) }),
  updateItem: (data) => apiRequest(`items/${data.id}/`, { method: 'PUT', body: JSON.stringify(data) }),
  deleteItem: (id) => apiRequest(`items/${id}/`, { method: 'DELETE' }),

  // Uniform Configurations
  fetchConfigurations: () => apiRequest('configurations/'),
  saveConfiguration: (classId, gender, items) => apiRequest('configurations/', {
    method: 'POST',
    body: JSON.stringify({ classId, gender, items })
  }),

  // Tailoring Costs
  fetchTailoringCosts: (academicYearId) => apiRequest(`tailoring-costs/${academicYearId ? `?academic_year_id=${academicYearId}` : ''}`),
  saveTailoringCost: (classId, gender, itemId, cost, academicYearId) => apiRequest('tailoring-costs/', {
    method: 'POST',
    body: JSON.stringify({ classId, gender, itemId, cost, academicYearId })
  }),

  // Student Counts
  fetchStudentCounts: (academicYearId) => apiRequest(`student-counts/${academicYearId ? `?academic_year_id=${academicYearId}` : ''}`),
  saveStudentCount: (schoolId, classId, countData, academicYearId) => apiRequest('student-counts/', {
    method: 'POST',
    body: JSON.stringify({ schoolId, classId, academicYearId, ...countData })
  }),

  // Textbooks
  fetchTextbooks: (syllabus) => apiRequest(`textbooks/${syllabus ? `?syllabus=${encodeURIComponent(syllabus)}` : ''}`),
  createTextbook: (data) => apiRequest('textbooks/', { method: 'POST', body: JSON.stringify(data) }),
  updateTextbook: (data) => apiRequest(`textbooks/${data.id}/`, { method: 'PUT', body: JSON.stringify(data) }),
  deleteTextbook: (id) => apiRequest(`textbooks/${id}/`, { method: 'DELETE' }),

  // Textbook Distributions
  fetchTextbookDistributions: (syllabus, academicYearId) => {
    const params = [];
    if (syllabus) params.push(`syllabus=${encodeURIComponent(syllabus)}`);
    if (academicYearId) params.push(`academic_year_id=${academicYearId}`);
    const query = params.length > 0 ? `?${params.join('&')}` : '';
    return apiRequest(`textbook-distributions/${query}`);
  },
  saveTextbookDistribution: (schoolId, classId, textbookId, counts, academicYearId) => apiRequest('textbook-distributions/', {
    method: 'POST',
    body: JSON.stringify({ schoolId, classId, textbookId, academicYearId, ...counts })
  }),

  // Academic Years
  fetchAcademicYears: () => apiRequest('academic-years/'),
  createAcademicYear: (data) => apiRequest('academic-years/', { method: 'POST', body: JSON.stringify(data) }),
  updateAcademicYear: (data) => apiRequest(`academic-years/${data.id}/`, { method: 'PUT', body: JSON.stringify(data) }),
  setAcademicYearActive: (id) => apiRequest(`academic-years/${id}/`, { method: 'PATCH', body: JSON.stringify({ is_active: true }) }),
  deleteAcademicYear: (id) => apiRequest(`academic-years/${id}/`, { method: 'DELETE' }),

  // Cloth Stocks
  fetchClothStocks: () => apiRequest('cloth-stocks/'),

  // Tailors
  fetchTailors: () => apiRequest('tailors/'),

  // Tailoring Assignments
  fetchTailorAssignments: (academicYearId) => apiRequest(`tailor-assignments/${academicYearId ? `?academic_year_id=${academicYearId}` : ''}`),

  // User Roles
  fetchUserRoles: () => apiRequest('user-roles/'),

  // Uniform Distributions
  fetchUniformDistributions: (academicYearId) => apiRequest(`uniform-distributions/${academicYearId ? `?academic_year_id=${academicYearId}` : ''}`),
  saveUniformDistribution: (data) => apiRequest('uniform-distributions/', { method: 'POST', body: JSON.stringify(data) }),

  // Uniform Requirements
  fetchUniformRequirements: (academicYearId) => apiRequest(`uniform-requirements/${academicYearId ? `?academic_year_id=${academicYearId}` : ''}`),

  // Textbook Requirements
  fetchTextbookRequirements: (academicYearId) => apiRequest(`textbook-requirements/${academicYearId ? `?academic_year_id=${academicYearId}` : ''}`),

  // Excel Replication Data
  fetchExcelReplicationData: (sheetName) => apiRequest(`reports/excel-data/?sheet=${encodeURIComponent(sheetName)}`),
  
  // Database status & seeding
  fetchDatabaseStatus: () => apiRequest('reports/db-status/'),
  seedDatabase: () => apiRequest('reports/seed-db/', { method: 'POST' }),
  
  // Upload Student Count Excel
  uploadStudentCountExcel: async (file) => {
    const formData = new FormData();
    formData.append('file', file);
    
    const url = `${BASE_URL}student-counts/upload-excel/`;
    try {
      const token = localStorage.getItem('token');
      const response = await fetch(url, {
        method: 'POST',
        headers: {
          ...(token && { 'Authorization': `Token ${token}` })
        },
        body: formData
      });
      const data = await response.json();
      if (!response.ok) {
        throw new Error(data.error || `HTTP Error: ${response.status}`);
      }
      return data;
    } catch (error) {
      console.error('API Error on student-counts/upload-excel/:', error);
      throw error;
    }
  },

  // Get download URL for recalculated replication sheets
  getDownloadExcelReplicationUrl: (workbookName) => {
    return `${BASE_URL}reports/download-excel/?workbook=${encodeURIComponent(workbookName)}`;
  },

  // Excel Template Downloads
  downloadSchoolTemplate: () => downloadFile('schools/template/', 'school_template.xlsx'),
  downloadRegionTemplate: () => downloadFile('regions/template/', 'region_template.xlsx'),
  downloadZoneTemplate: () => downloadFile('zones/template/', 'zone_template.xlsx'),
  downloadTextbookTemplate: () => downloadFile('textbooks/template/', 'textbook_template.xlsx'),
  downloadStudentCountTemplate: () => downloadFile('student-counts/template/', 'student_count_template.xlsx'),
  downloadUniformItemTemplate: () => downloadFile('items/template/', 'uniform_item_template.xlsx'),
  downloadUniformConfigTemplate: () => downloadFile('configurations/template/', 'uniform_config_template.xlsx'),
  downloadTailoringCostTemplate: () => downloadFile('tailoring-costs/template/', 'tailoring_cost_template.xlsx'),
  downloadNotebookItemTemplate: () => downloadFile('notebook-items/template/', 'notebook_item_template.xlsx'),
  downloadNotebookConfigTemplate: () => downloadFile('notebook-configs/template/', 'notebook-configs-template.xlsx'),
  uploadNotebookConfigs: (file) => uploadFile('notebook-configs/bulk-upload/', file),
  
  downloadTextbookDistributionTemplate: (params) => downloadFile('textbook-distributions/template/', 'textbook-distribution-template.xlsx', params),
  uploadTextbookDistributions: (file) => uploadFile('textbook-distributions/bulk-upload/', file),
  
  downloadNotebookDistributionTemplate: (params) => downloadFile('notebook-distributions/template/', 'notebook-distribution-template.xlsx', params),
  uploadNotebookDistributions: (file) => uploadFile('notebook-distributions/bulk-upload/', file),
  uploadRegions: (file) => uploadFile('regions/bulk-upload/', file),
  uploadZones: (file) => uploadFile('zones/bulk-upload/', file),
  uploadTextbooks: (file) => uploadFile('textbooks/bulk-upload/', file),
  uploadStudentCounts: (file) => uploadFile('student-counts/bulk-upload/', file),
  uploadUniformItems: (file) => uploadFile('items/bulk-upload/', file),

  // Excel Bulk Uploads
  uploadSchools: (file) => uploadFile('schools/bulk-upload/', file),
  uploadUniformConfigs: (file) => uploadFile('configurations/bulk-upload/', file),
  downloadUniformDistributionTemplate: () => downloadFile('uniform-distributions/template/', 'uniform-distribution-template.xlsx'),
  uploadUniformDistributions: (file) => uploadFile('uniform-distributions/bulk-upload/', file),
  uploadTailoringCosts: (file) => uploadFile('tailoring-costs/bulk-upload/', file),
  uploadNotebookItems: (file) => uploadFile('notebook-items/bulk-upload/', file),

  // School Curriculums
  fetchSchoolCurriculums: (params = {}) => {
    const query = new URLSearchParams(params).toString();
    return apiRequest(`school-curriculums/${query ? `?${query}` : ''}`);
  },

  // Notebook Items
  fetchNotebookItems: () => apiRequest('notebook-items/'),
  createNotebookItem: (data) => apiRequest('notebook-items/', { method: 'POST', body: JSON.stringify(data) }),
  updateNotebookItem: (data) => apiRequest(`notebook-items/${data.id}/`, { method: 'PUT', body: JSON.stringify(data) }),
  deleteNotebookItem: (id) => apiRequest(`notebook-items/${id}/`, { method: 'DELETE' }),

  // Notebook Configurations
  fetchNotebookConfigs: (params = {}) => {
    const query = new URLSearchParams(params).toString();
    return apiRequest(`notebook-configs/${query ? `?${query}` : ''}`);
  },
  saveNotebookConfig: (data) => apiRequest('notebook-configs/', { method: 'POST', body: JSON.stringify(data) }),

  // Notebook Distributions
  fetchNotebookDistributions: (params = {}) => {
    const query = new URLSearchParams(params).toString();
    return apiRequest(`notebook-distributions/${query ? `?${query}` : ''}`);
  },
  saveNotebookDistribution: (data) => apiRequest('notebook-distributions/', {
    method: 'POST',
    body: JSON.stringify(data)
  }),

  // Notebook Requirements
  fetchNotebookRequirements: (params = {}) => {
    const query = new URLSearchParams(params).toString();
    return apiRequest(`notebook-requirements/${query ? `?${query}` : ''}`);
  },

  // School Benefit Settings
  fetchSchoolBenefitSettings: () => apiRequest('school-benefit-settings/'),
  updateSchoolBenefitSettings: (id, data) => apiRequest(`school-benefit-settings/${id}/`, {
    method: 'PUT',
    body: JSON.stringify(data)
  }),

  // Benefit Class Configurations
  fetchBenefitClassConfigs: (params = {}) => {
    const query = new URLSearchParams(params).toString();
    return apiRequest(`benefit-class-configs/${query ? `?${query}` : ''}`);
  },
  saveBenefitClassConfig: (data) => apiRequest('benefit-class-configs/', {
    method: 'POST',
    body: JSON.stringify(data)
  }),

  // Global Budgets
  fetchGlobalBudget: (academicYearId) => {
    return apiRequest(`global-budgets/${academicYearId ? `?academic_year_id=${academicYearId}` : ''}`);
  },
  saveGlobalBudget: (data) => apiRequest('global-budgets/', {
    method: 'POST',
    body: JSON.stringify(data)
  }),

  // Users
  fetchUsers: () => apiRequest('users/'),
  createUser: (data) => apiRequest('users/', { method: 'POST', body: JSON.stringify(data) }),
  deleteUser: (id) => apiRequest(`users/${id}/`, { method: 'DELETE' }),
};

