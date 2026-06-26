import os
import django
import random
from datetime import date

os.environ.setdefault('DJANGO_SETTINGS_MODULE', 'backend.settings')
django.setup()

from dms_api.models import (
    School, ClassLevel, AcademicYear, Textbook, NotebookItem, 
    TextbookDistribution, NotebookDistribution, GlobalBudget,
    UniformItem, ClothStock, UniformDistribution
)

def run():
    ay = AcademicYear.objects.first()
    classes = list(ClassLevel.objects.all())
    schools = list(School.objects.all())[:20] # Take 20 schools for distribution
    
    # 1. Allocate Budget
    print("Allocating Global Budget...")
    GlobalBudget.objects.update_or_create(
        academic_year=ay,
        defaults={
            'uniform_budget': 5000000.00,
            'ncert_books_budget': 3000000.00,
            'samacheer_books_budget': 2000000.00,
            'ncert_notes_budget': 1500000.00,
            'samacheer_notes_budget': 1000000.00
        }
    )
    
    # 2. Add Old Stock for Textbooks
    print("Seeding Old Stock for Textbooks...")
    textbooks = Textbook.objects.all()
    for tb in textbooks:
        tb.old_stock = random.randint(100, 500)
        tb.rate = random.randint(50, 200) # Give it a random rate if it doesn't have one
        tb.save()
        
    # 3. Add Old Stock for Notebooks
    print("Seeding Old Stock for Notebooks...")
    notebooks = NotebookItem.objects.all()
    for nb in notebooks:
        nb.old_stock = random.randint(200, 1000)
        nb.cost = random.randint(20, 100)
        nb.save()
        
    # 4. Add Cloth Stock
    print("Seeding Cloth Stock...")
    ClothStock.objects.all().delete()
    uniform_items = UniformItem.objects.all()
    for u in uniform_items:
        ClothStock.objects.create(
            item=u,
            available_meter=random.randint(500, 2000),
            received_date=date.today()
        )
        
    # 5. Distribution Data
    print("Seeding Distribution Data for Schools...")
    TextbookDistribution.objects.all().delete()
    NotebookDistribution.objects.all().delete()
    UniformDistribution.objects.all().delete()
    
    tb_dists = []
    nb_dists = []
    
    for s in schools:
        for c in classes:
            b_count = random.randint(10, 30)
            g_count = random.randint(10, 30)
            total = b_count + g_count
            
            # Textbooks for this class
            class_tbs = textbooks.filter(class_level=c)
            for tb in class_tbs:
                tb_dists.append(TextbookDistribution(
                    school=s,
                    class_level=c,
                    textbook=tb,
                    academic_year=ay,
                    boys_count=b_count,
                    girls_count=g_count,
                    old_stock=random.randint(0, 10) # School-level old stock
                ))
            
            # Notebooks (give random notebooks)
            for nb in notebooks[:2]:
                nb_dists.append(NotebookDistribution(
                    school=s,
                    class_level=c,
                    notebook_item=nb,
                    academic_year=ay,
                    boys_count=b_count,
                    girls_count=g_count,
                    distributed_quantity=total * 2, # 2 notebooks per student
                    old_stock=random.randint(0, 20),
                    distribution_date=date.today()
                ))
                
    TextbookDistribution.objects.bulk_create(tb_dists)
    NotebookDistribution.objects.bulk_create(nb_dists)

    print("Successfully seeded Budget, Old Stock, and Distribution Data!")

if __name__ == '__main__':
    run()
