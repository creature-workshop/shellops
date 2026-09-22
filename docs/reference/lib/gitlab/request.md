# lib/gitlab/request.sh (fragment)

How a GitLab request is authorised and sent: the token check, the headers, the GraphQL documents and their variables, REST pagination, and the mutation error check.

## Private functions

- `__gitlab__validate_token`
- `__gitlab__http_opts`
- `__gitlab__iid_var`
- `__gitlab__load_graphql`
- `__gitlab__graphql`
- `__gitlab__rest_paginate`
- `__gitlab__check_mutation_errors`

