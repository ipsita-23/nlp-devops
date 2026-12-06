class nl2sql_nrpe {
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
    source  => 'puppet:///modules/nl2sql_nrpe/nrpe.cfg',
    mode    => '0644',
    require => Package['nagios-nrpe-server'],
    notify  => Service['nagios-nrpe-server'],
  }

  service { 'nagios-nrpe-server':
    ensure  => running,
    enable  => true,
    require => [File['/opt/nl2sql/bin/check-host', '/etc/sudoers.d/nl2sql-nrpe', '/etc/nagios/nrpe.cfg'],
                Package['monitoring-plugins-basic', 'sqlite3'], Service['nl2sql']],
  }
}
