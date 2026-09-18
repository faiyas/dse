import React, { createContext, useState, useEffect, useCallback, useContext } from 'react';
import { api } from '../services/endpoints';
import { AuthContext } from './AuthContext';

export const AppContext = createContext();

export const AppProvider = ({ children }) => {
  // --- States ---
  const [classLevels, setClassLevels] = useState([]);
  const [genders, setGenders] = useState([]);
  const [statuses, setStatuses] = useState([]);
  const [regions, setRegions] = useState([]);
  const [zones, setZones] = useState([]);
  const [schools, setSchools] = useState([]);
  const [casteCategories, setCasteCategories] = useState([]);
  const [uniformItems, setUniformItems] = useState([]);
  const [uniformConfigurations, setUniformConfigurations] = useState([]);
  const [tailoringCosts, setTailoringCosts] = useState([]);
  const [studentCounts, setStudentCounts] = useState([]);
  const [textbooks, setTextbooks] = useState([]);
  const [textbookDistributions, setTextbookDistributions] = useState([]);

  // New Operational States
  const [academicYears, setAcademicYears] = useState([]);
  const [selectedYearId, setSelectedYearId] = useState('');
  const [tailors, setTailors] = useState([]);
  const [clothStocks, setClothStocks] = useState([]);
  const [uniformDistributions, setUniformDistributions] = useState([]);
  const [uniformRequirements, setUniformRequirements] = useState([]);
  const [textbookRequirements, setTextbookRequirements] = useState([]);

  // Notebooks & School Benefit States
  const [notebookItems, setNotebookItems] = useState([]);
  const [notebookConfigurations, setNotebookConfigurations] = useState([]);
  const [notebookDistributions, setNotebookDistributions] = useState([]);
  const [notebookRequirements, setNotebookRequirements] = useState([]);
  const [schoolCurriculums, setSchoolCurriculums] = useState([]);
  const [schoolBenefitSettings, setSchoolBenefitSettings] = useState([]);
  const [benefitClassConfigurations, setBenefitClassConfigurations] = useState([]);
  const [allocatedBudgets, setAllocatedBudgets] = useState({
    clothBudget: 0,
    stitchingBudget: 0,
    ncertBooks: 0,
    samacheerBooks: 0,
    ncertNotes: 0,
    samacheerNotes: 0
  });

  const [loading, setLoading] = useState(true);
  const { token } = useContext(AuthContext);

  // --- Data Loader ---
  const refreshData = useCallback(async (forcedYearId) => {
    if (!token) return;
    try {
      const unwrap = (data) => {
        if (!data) return [];
        if (Array.isArray(data)) return data;
        if (Array.isArray(data.results)) return data.results;
        return [];
      };

      const academicYearsData = await api.fetchAcademicYears();
      const unwrappedYears = unwrap(academicYearsData);
      setAcademicYears(unwrappedYears);

      const activeYearId = forcedYearId || selectedYearId || (unwrappedYears.find(y => y.is_active) || unwrappedYears[0])?.id;
      if (activeYearId && activeYearId !== selectedYearId) {
        setSelectedYearId(activeYearId);
      }

      const [
        classLevelsData,
        gendersData,
        statusesData,
        regionsData,
        zonesData,
        schoolsData,
        castesData,
        itemsData,
        configsData,
        costsData,
        countsData,
        textbooksData,
        distributionsData,
        tailorsData,
        clothStocksData,
        uniformDistributionsData,
        uniformReqsData,
        textbookReqsData,
        notebookItemsData,
        notebookConfigsData,
        notebookDistributionsData,
        notebookRequirementsData,
        schoolCurriculumsData,
        schoolBenefitSettingsData,
        benefitClassConfigsData,
        globalBudgetsData
      ] = await Promise.all([
        api.fetchClassLevels(),
        api.fetchGenders(),
        api.fetchStatuses(),
        api.fetchRegions(),
        api.fetchZones(),
        api.fetchSchools(),
        api.fetchCastes(),
        api.fetchItems(),
        api.fetchConfigurations(),
        api.fetchTailoringCosts(activeYearId),
        api.fetchStudentCounts(activeYearId),
        api.fetchTextbooks(),
        api.fetchTextbookDistributions(null, activeYearId),
        api.fetchTailors(),
        api.fetchClothStocks(),
        api.fetchUniformDistributions(activeYearId),
        api.fetchUniformRequirements(activeYearId),
        api.fetchTextbookRequirements(activeYearId),
        api.fetchNotebookItems(),
        api.fetchNotebookConfigs(),
        api.fetchNotebookDistributions({ academic_year_id: activeYearId }),
        api.fetchNotebookRequirements({ academic_year_id: activeYearId }),
        api.fetchSchoolCurriculums(),
        api.fetchSchoolBenefitSettings(),
        api.fetchBenefitClassConfigs({ academic_year_id: activeYearId }),
        api.fetchGlobalBudget(activeYearId)
      ]);

      setClassLevels(unwrap(classLevelsData));
      setGenders(unwrap(gendersData));
      setStatuses(unwrap(statusesData));
      setRegions(unwrap(regionsData));
      setZones(unwrap(zonesData));
      setSchools(unwrap(schoolsData));
      setCasteCategories(unwrap(castesData));
      setUniformItems(unwrap(itemsData));
      setUniformConfigurations(unwrap(configsData));
      setTailoringCosts(unwrap(costsData));
      setStudentCounts(unwrap(countsData));
      setTextbooks(unwrap(textbooksData));
      setTextbookDistributions(unwrap(distributionsData));
      setTailors(unwrap(tailorsData));
      setClothStocks(unwrap(clothStocksData));
      setUniformDistributions(unwrap(uniformDistributionsData));
      setUniformRequirements(unwrap(uniformReqsData));
      setTextbookRequirements(unwrap(textbookReqsData));
      setNotebookItems(unwrap(notebookItemsData));
      setNotebookConfigurations(unwrap(notebookConfigsData));
      setNotebookDistributions(unwrap(notebookDistributionsData));
      setNotebookRequirements(unwrap(notebookRequirementsData));
      setSchoolCurriculums(unwrap(schoolCurriculumsData));
      setSchoolBenefitSettings(unwrap(schoolBenefitSettingsData));
      setBenefitClassConfigurations(unwrap(benefitClassConfigsData));

      const globalBudgetsList = unwrap(globalBudgetsData);
      if (globalBudgetsList.length > 0) {
        const gb = globalBudgetsList[0];
        setAllocatedBudgets({
          clothBudget: parseFloat(gb.cloth_budget) || 0,
          stitchingBudget: parseFloat(gb.stitching_budget) || 0,
          ncertBooks: parseFloat(gb.ncert_books_budget) || 0,
          samacheerBooks: parseFloat(gb.samacheer_books_budget) || 0,
          ncertNotes: parseFloat(gb.ncert_notes_budget) || 0,
          samacheerNotes: parseFloat(gb.samacheer_notes_budget) || 0,
          id: gb.id
        });
      } else {
        setAllocatedBudgets({
          clothBudget: 0,
          stitchingBudget: 0,
          ncertBooks: 0,
          samacheerBooks: 0,
          ncertNotes: 0,
          samacheerNotes: 0
        });
      }
    } catch (e) {
      console.error("Error refreshing application data from Django REST API:", e);
    }
  }, [selectedYearId, token]);

  // Method to handle changing academic year
  const changeAcademicYear = async (yearId) => {
    setSelectedYearId(yearId);
    setLoading(true);
    try {
      await api.setAcademicYearActive(yearId);
    } catch (e) {
      console.error("Failed to mark academic year active:", e);
    }
    await refreshData(yearId);
    setLoading(false);
  };

  useEffect(() => {
    if (token) {
      refreshData().finally(() => setLoading(false));
    } else {
      setLoading(false);
    }
  }, [refreshData, token]);

  // --- CRUD Operations linked to endpoints ---

  const saveAllocatedBudgets = async (budgetData) => {
    try {
      if (!selectedYearId) {
        console.error("No academic year selected");
        return;
      }
      const dataToSave = {
        academicYearId: selectedYearId,
        cloth_budget: budgetData.clothBudget,
        stitching_budget: budgetData.stitchingBudget,
        ncert_books_budget: budgetData.ncertBooks,
        samacheer_books_budget: budgetData.samacheerBooks,
        ncert_notes_budget: budgetData.ncertNotes,
        samacheer_notes_budget: budgetData.samacheerNotes
      };
      await api.saveGlobalBudget(dataToSave);
      setAllocatedBudgets({ ...budgetData, academicYearId: selectedYearId });
    } catch (e) {
      console.error("API error saving global budget:", e);
      throw e;
    }
  };

  // Regions
  const addRegion = async (region) => {
    try {
      await api.createRegion(region);
      await refreshData();
    } catch (e) {
      console.error("API error adding region:", e);
    }
  };

  const updateRegion = async (updatedRegion) => {
    try {
      await api.updateRegion(updatedRegion);
      await refreshData();
    } catch (e) {
      console.error("API error updating region:", e);
    }
  };

  const deleteRegion = async (id) => {
    try {
      await api.deleteRegion(id);
      await refreshData();
    } catch (e) {
      console.error("API error deleting region:", e);
    }
  };

  // Zones
  const addZone = async (zone) => {
    try {
      await api.createZone(zone);
      await refreshData();
    } catch (e) {
      console.error("API error adding zone:", e);
    }
  };

  const updateZone = async (updatedZone) => {
    try {
      await api.updateZone(updatedZone);
      await refreshData();
    } catch (e) {
      console.error("API error updating zone:", e);
    }
  };

  const deleteZone = async (id) => {
    try {
      await api.deleteZone(id);
      await refreshData();
    } catch (e) {
      console.error("API error deleting zone:", e);
    }
  };

  // Schools
  const addSchool = async (school) => {
    try {
      const res = await api.createSchool(school);
      await refreshData();
      return res;
    } catch (e) {
      console.error("API error adding school:", e);
      throw e;
    }
  };

  const updateSchool = async (updatedSchool) => {
    try {
      const res = await api.updateSchool(updatedSchool);
      await refreshData();
      return res;
    } catch (e) {
      console.error("API error updating school:", e);
      throw e;
    }
  };

  const deleteSchool = async (id) => {
    try {
      await api.deleteSchool(id);
      await refreshData();
    } catch (e) {
      console.error("API error deleting school:", e);
    }
  };


  // Uniform Items
  const addUniformItem = async (item) => {
    try {
      await api.createItem(item);
      await refreshData();
    } catch (e) {
      console.error("API error adding item:", e);
    }
  };

  const updateUniformItem = async (updatedItem) => {
    try {
      await api.updateItem(updatedItem);
      await refreshData();
    } catch (e) {
      console.error("API error updating item:", e);
    }
  };

  const deleteUniformItem = async (id) => {
    try {
      await api.deleteItem(id);
      await refreshData();
    } catch (e) {
      console.error("API error deleting item:", e);
    }
  };

  // Uniform Configurations
  const saveUniformConfiguration = async (classId, gender, items) => {
    try {
      await api.saveConfiguration(classId, gender, items);
      await refreshData();
    } catch (e) {
      console.error("API error saving uniform configuration:", e);
    }
  };

  // Tailoring Costs
  const updateTailoringCost = async (classId, gender, itemId, cost) => {
    try {
      await api.saveTailoringCost(classId, gender, itemId, cost, selectedYearId);
      await refreshData();
    } catch (e) {
      console.error("API error saving tailoring cost:", e);
    }
  };

  // Student Counts
  const saveStudentCount = async (schoolId, classId, countData) => {
    try {
      await api.saveStudentCount(schoolId, classId, countData, selectedYearId);
      await refreshData();
    } catch (e) {
      console.error("API error saving student count:", e);
    }
  };

  // Textbooks
  const addTextbook = async (textbook) => {
    try {
      await api.createTextbook(textbook);
      await refreshData();
    } catch (e) {
      console.error("API error adding textbook:", e);
    }
  };

  const updateTextbook = async (updatedTextbook) => {
    try {
      await api.updateTextbook(updatedTextbook);
      await refreshData();
    } catch (e) {
      console.error("API error updating textbook:", e);
    }
  };

  const deleteTextbook = async (id) => {
    try {
      await api.deleteTextbook(id);
      await refreshData();
    } catch (e) {
      console.error("API error deleting textbook:", e);
    }
  };

  // Textbook Distributions
  const saveTextbookDistribution = async (schoolId, classId, textbookId, counts) => {
    try {
      await api.saveTextbookDistribution(schoolId, classId, textbookId, counts, selectedYearId);
      await refreshData();
    } catch (e) {
      console.error("API error saving textbook distribution:", e);
    }
  };

  // Notebook Items CRUD
  const addNotebookItem = async (item) => {
    try {
      await api.createNotebookItem(item);
      await refreshData();
    } catch (e) {
      console.error("API error adding notebook item:", e);
      throw e;
    }
  };

  const updateNotebookItem = async (updatedItem) => {
    try {
      await api.updateNotebookItem(updatedItem);
      await refreshData();
    } catch (e) {
      console.error("API error updating notebook item:", e);
      throw e;
    }
  };

  const deleteNotebookItem = async (id) => {
    try {
      await api.deleteNotebookItem(id);
      await refreshData();
    } catch (e) {
      console.error("API error deleting notebook item:", e);
      throw e;
    }
  };

  // Notebook Configurations
  const saveNotebookConfiguration = async (curriculum, classId, rows) => {
    try {
      const payload = {
        curriculum,
        classId,
        items: rows.map(r => ({
          notebookItemId: parseInt(r.notebookItemId),
          quantity: parseInt(r.quantity)
        }))
      };
      await api.saveNotebookConfig(payload);
      await refreshData();
    } catch (e) {
      console.error("API error saving notebook configuration:", e);
      throw e;
    }
  };

  // Notebook Distributions
  const saveNotebookDistribution = async (data) => {
    try {
      await api.saveNotebookDistribution({ ...data, academicYearId: selectedYearId });
      await refreshData();
    } catch (e) {
      console.error("API error saving notebook distribution:", e);
    }
  };

  const saveUniformDistribution = async (data) => {
    try {
      await api.saveUniformDistribution({ ...data, academicYearId: selectedYearId });
      await refreshData();
      return true;
    } catch (err) {
      console.error('Failed to save uniform distribution', err);
      return false;
    }
  };

  // School Benefit Settings
  const updateSchoolBenefitSettings = async (id, data) => {
    try {
      await api.updateSchoolBenefitSettings(id, data);
      await refreshData();
    } catch (e) {
      console.error("API error updating school benefit settings:", e);
    }
  };

  // Benefit Class Configurations
  const saveBenefitClassConfig = async (data) => {
    try {
      await api.saveBenefitClassConfig({ ...data, academicYearId: selectedYearId });
      await refreshData();
    } catch (e) {
      console.error("API error saving benefit class config:", e);
    }
  };

  return (
    <AppContext.Provider value={{
      classLevels,
      genders,
      statuses,
      regions,
      zones,
      schools,
      casteCategories,
      uniformItems,
      uniformConfigurations,
      tailoringCosts,
      studentCounts,
      textbooks,
      textbookDistributions,
      academicYears,
      selectedYearId,
      tailors,
      clothStocks,
      uniformDistributions,
      uniformRequirements,
      textbookRequirements,
      notebookItems,
      notebookConfigurations,
      notebookDistributions,
      notebookRequirements,
      schoolCurriculums,
      schoolBenefitSettings,
      benefitClassConfigurations,
      allocatedBudgets,
      setAllocatedBudgets,
      saveAllocatedBudgets,
      loading,
      
      addRegion, updateRegion, deleteRegion,
      addZone, updateZone, deleteZone,
      addSchool, updateSchool, deleteSchool,
      
      addUniformItem, updateUniformItem, deleteUniformItem,
      saveUniformConfiguration,
      updateTailoringCost,
      saveStudentCount,
      addTextbook, updateTextbook, deleteTextbook,
      saveTextbookDistribution,
      addNotebookItem, updateNotebookItem, deleteNotebookItem,
      saveNotebookConfiguration,
      saveNotebookDistribution,
      saveUniformDistribution,
      updateSchoolBenefitSettings,
      saveBenefitClassConfig,
      changeAcademicYear,
      refreshData
    }}>
      {children}
    </AppContext.Provider>
  );
};
