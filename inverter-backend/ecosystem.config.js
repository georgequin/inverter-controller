module.exports = {
  apps: [
    {
      name: 'inverter-backend',
      script: 'dist/index.js',
      cwd: '/var/www/inverter_backend',
      instances: 1,
      exec_mode: 'fork',
      env_production: {
        NODE_ENV: 'production',
      },
    },
  ],
};
