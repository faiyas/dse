import React from 'react';
import Reports from '../reports/Reports';

const NotebookReports = ({ curriculum = 'NCERT' }) => {
  return (
    <Reports 
      fixedSubReport="notebooks" 
      fixedSyllabus={curriculum} 
    />
  );
};

export default NotebookReports;
