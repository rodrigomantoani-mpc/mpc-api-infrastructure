# Multi-stage Dockerfile for Laravel MPC API
# Optimized for production deployment

# Build stage
FROM php:8.2-fpm-alpine AS builder

# Install system dependencies
RUN apk add --no-cache \
    build-base \
    freetype-dev \
    libjpeg-turbo-dev \
    libpng-dev \
    libzip-dev \
    zip \
    jpegoptim optipng pngquant gifsicle \
    vim \
    unzip \
    git \
    curl \
    oniguruma-dev \
    mysql-client \
    supervisor

# Install PHP extensions
RUN docker-php-ext-configure gd --with-freetype --with-jpeg
RUN docker-php-ext-install \
    pdo_mysql \
    mbstring \
    zip \
    exif \
    pcntl \
    gd \
    bcmath \
    opcache

# Install Composer
COPY --from=composer:latest /usr/bin/composer /usr/bin/composer

# Set working directory
WORKDIR /var/www/html

# Copy composer files
COPY ../mpc-api/composer.json ../mpc-api/composer.lock ./

# Install PHP dependencies
RUN composer install --no-dev --optimize-autoloader --no-scripts --no-interaction

# Copy application code
COPY ../mpc-api/ .

# Set proper permissions
RUN chown -R www-data:www-data /var/www/html \
    && chmod -R 755 /var/www/html/storage \
    && chmod -R 755 /var/www/html/bootstrap/cache

# Production stage
FROM php:8.2-fpm-alpine AS production

# Install production dependencies
RUN apk add --no-cache \
    freetype \
    libjpeg-turbo \
    libpng \
    libzip \
    jpegoptim optipng pngquant gifsicle \
    mysql-client \
    nginx \
    supervisor \
    curl

# Install PHP extensions (same as builder)
RUN docker-php-ext-configure gd --with-freetype --with-jpeg
RUN docker-php-ext-install \
    pdo_mysql \
    mbstring \
    zip \
    exif \
    pcntl \
    gd \
    bcmath \
    opcache

# Copy PHP configuration
COPY docker/php.ini /usr/local/etc/php/conf.d/99-app.ini

# Copy Nginx configuration
COPY docker/nginx.conf /etc/nginx/nginx.conf
COPY docker/default.conf /etc/nginx/http.d/default.conf

# Copy Supervisor configuration
COPY docker/supervisord.conf /etc/supervisor/conf.d/supervisord.conf

# Create nginx user and set working directory
RUN addgroup -g 1000 -S nginx && \
    adduser -u 1000 -D -S -G nginx nginx

WORKDIR /var/www/html

# Copy application from builder stage
COPY --from=builder --chown=nginx:nginx /var/www/html .

# Create required directories and set permissions
RUN mkdir -p /var/log/supervisor \
    && mkdir -p /run/nginx \
    && chown -R nginx:nginx /var/www/html \
    && chown -R nginx:nginx /var/log/supervisor \
    && chown -R nginx:nginx /run/nginx

# Health check
HEALTHCHECK --interval=30s --timeout=3s --start-period=60s --retries=3 \
    CMD curl -f http://localhost/health || exit 1

# Expose port
EXPOSE 80

# Switch to nginx user
USER nginx

# Start supervisor
CMD ["/usr/bin/supervisord", "-c", "/etc/supervisor/conf.d/supervisord.conf"]
