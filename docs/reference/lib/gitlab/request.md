# lib/gitlab/request.sh (fragment)

How a GitLab request is authorised and sent: the token check, the headers, the GraphQL documents and their variables, REST pagination, and the mutation error check.

## Private functions

`__gitlab_api__validate_token`, `__gitlab_api__http_opts`, `__gitlab_api__iid_var`, `__gitlab_api__load_graphql`, `__gitlab_api__graphql`, `__gitlab_api__rest_paginate`, `__gitlab_api__check_mutation_errors`

