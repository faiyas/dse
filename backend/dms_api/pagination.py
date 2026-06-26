from rest_framework.pagination import PageNumberPagination
from rest_framework.response import Response
from rest_framework.exceptions import NotFound
from collections import OrderedDict

class TolerantPageNumberPagination(PageNumberPagination):
    """
    A custom pagination class that returns an empty list instead of
    a 404 Not Found error when a user requests a page that is out of bounds.
    This helps the frontend recover gracefully when the underlying dataset shrinks.
    """
    page_size_query_param = 'page_size'
    max_page_size = 10000

    def paginate_queryset(self, queryset, request, view=None):
        try:
            return super().paginate_queryset(queryset, request, view)
        except NotFound:
            # The page is out of bounds
            self.page = None
            self.request = request
            # Get the paginator to at least know the total count if possible
            page_size = self.get_page_size(request)
            if not page_size:
                self.total_count = 0
            else:
                paginator = self.django_paginator_class(queryset, page_size)
                self.total_count = paginator.count
            return []
            
    def get_paginated_response(self, data):
        if self.page is None:
            return Response(OrderedDict([
                ('count', getattr(self, 'total_count', 0)),
                ('next', None),
                ('previous', None),
                ('results', [])
            ]))
        return super().get_paginated_response(data)
