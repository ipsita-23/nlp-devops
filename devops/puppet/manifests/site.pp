node 'app-node', 'lima-nl2sql-app-node' {
  include nl2sql_base
  include nl2sql_app
  include nl2sql_nginx
  include nl2sql_nrpe
}

node 'ops-node', 'lima-nl2sql-ops-node' {
  include nl2sql_base
  include nl2sql_monitor
}
