class nl2sql_monitor {
  $release = $facts['nl2sql_release']
  if $release !~ /^[0-9a-f]{40}$/ {
    fail('Set the nl2sql_release fact to the full staged commit SHA.')
  }
  $app_ip = $facts['nl2sql_app_ip'] ? {
    undef   => '192.168.56.10',
    default => $facts['nl2sql_app_ip'],
  }

  package { ['apache2', 'nagios4-core', 'nagios4-cgi',
             'nagios-nrpe-plugin', 'monitoring-plugins-basic', 'python3']:
    ensure => installed,
  }

  file { ['/usr/local/lib/nagios', '/usr/local/lib/nagios/plugins']:
    ensure => directory,
    mode   => '0755',
  }

  file { '/usr/local/lib/nagios/plugins/check_nl2sql_health':
    ensure => file,
    source => "/opt/nl2sql/staged/${release}/devops/nagios/check_nl2sql_health.py",
    mode   => '0755',
  }

  file { '/usr/local/lib/nagios/plugins/check_nl2sql_query':
    ensure => file,
    source => "/opt/nl2sql/staged/${release}/devops/bin/smoke.py",
    mode   => '0755',
  }

  file { '/etc/nagios4/conf.d/nl2sql.cfg':
    ensure  => file,
    content => epp('nl2sql_monitor/nl2sql.cfg.epp', { 'app_ip' => $app_ip }),
    mode    => '0644',
    require => Package['nagios4-core'],
    notify  => Exec['validate-nl2sql-nagios'],
  }

  exec { 'validate-nl2sql-nagios':
    command     => '/usr/sbin/nagios4 -v /etc/nagios4/nagios.cfg',
    refreshonly => true,
    notify      => Service['nagios4'],
  }

  service { 'nagios4':
    ensure  => running,
    enable  => true,
    require => [Exec['validate-nl2sql-nagios'], Package['nagios-nrpe-plugin', 'monitoring-plugins-basic'],
                File['/usr/local/lib/nagios/plugins/check_nl2sql_health',
                     '/usr/local/lib/nagios/plugins/check_nl2sql_query']],
  }

  file { '/etc/apache2/ports.conf':
    ensure  => file,
    content => "ServerName localhost\nListen 127.0.0.1:80\n",
    mode    => '0644',
    require => Package['apache2', 'nagios4-cgi'],
    notify  => Exec['prepare-nl2sql-apache-restart'],
  }

  # Package installation can restart Apache several times before Puppet refreshes it.
  exec { 'prepare-nl2sql-apache-restart':
    command     => '/usr/bin/systemctl reset-failed apache2.service',
    refreshonly => true,
    notify      => Service['apache2'],
  }

  service { 'apache2':
    ensure  => running,
    enable  => true,
    require => Exec['prepare-nl2sql-apache-restart'],
  }
}
