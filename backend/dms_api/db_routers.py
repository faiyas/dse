class StudentRouter:
    """
    A router to control all database operations on models in the
    dms_api application that are related to student counts.
    """
    route_app_labels = {'dms_api'}
    student_models = {'studentcount', 'castestudentcount', 'castecategory'}

    def db_for_read(self, model, **hints):
        if model._meta.model_name in self.student_models:
            return 'students'
        return 'default'

    def db_for_write(self, model, **hints):
        if model._meta.model_name in self.student_models:
            return 'students'
        return 'default'

    def allow_relation(self, obj1, obj2, **hints):
        # Allow cross-database foreign key relationships (e.g. StudentCount referencing School)
        return True

    def allow_migrate(self, db, app_label, model_name=None, **hints):
        if model_name in self.student_models:
            return db == 'students'
        return db == 'default'
