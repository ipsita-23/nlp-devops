class nl2sql_nrpe {
  $ops_ip = $facts['nl2sql_ops_ip'] ? {
    undef   => '192.168.56.20',
    default => $facts['nl2sql_ops_ip'],
  }

  package { ['nagios-nrpe-server', 'monitoring-plugins-basic', 'sudo']:
    ensure => installed,
  }

  file { '/opt/nl2sql/bin/check-host':
    ensure  => file,
    source  => 'puppet:///modules/nl2sql_nrpe/check-host',
    mode    => '0755',
    require => Class['nl2sql_base'],
  }

  file { '/etc/sudoers.d/nl2sql-nrpe':
    ensure       => file,
    mode         => '0440',
    content      => "nagios ALL=(nl2sql) NOPASSWD: /opt/nl2sql/bin/check-host database\n",
    validate_cmd => '/usr/sbin/visudo -cf %',
    require      => Package['sudo'],
  }

  file { '/etc/nagios/nrpe.cfg':
    ensure  => file,
    content => epp('nl2sql_nrpe/nrpe.cfg.epp', { 'ops_ip' => $ops_ip }),
    mode    => '0644',
    require => Package['nagios-nrpe-server'],
    notify  => Service['nagios-nrpe-server'],
  }

  service { 'nagios-nrpe-server':
    ensure  => running,
    enable  => true,
    require => [File['/opt/nl2sql/bin/check-host', '/etc/sudoers.d/nl2sql-nrpe', '/etc/nagios/nrpe.cfg'],
                Package['monitoring-plugins-basic', 'sqlite3']],
  }
}
