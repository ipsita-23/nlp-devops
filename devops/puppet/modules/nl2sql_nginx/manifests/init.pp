class nl2sql_nginx {
  package { 'nginx':
    ensure => installed,
  }

  file { '/etc/nginx/sites-enabled/default':
    ensure  => absent,
    require => Package['nginx'],
    notify  => Exec['validate-nl2sql-nginx'],
  }

  file { '/etc/nginx/sites-enabled/nl2sql':
    ensure  => file,
    source  => 'puppet:///modules/nl2sql_nginx/nl2sql.conf',
    mode    => '0644',
    require => Package['nginx'],
    notify  => Exec['validate-nl2sql-nginx'],
  }

  exec { 'validate-nl2sql-nginx':
    command     => '/usr/sbin/nginx -t',
    refreshonly => true,
    notify      => Service['nginx'],
  }

  service { 'nginx':
    ensure  => running,
    enable  => true,
    require => [Exec['validate-nl2sql-nginx'], Service['nl2sql']],
  }
}
