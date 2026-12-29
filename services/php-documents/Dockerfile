FROM php:8.2-apache

ENV APACHE_DOCUMENT_ROOT=/var/www/edukongo-documents/public

RUN sed -ri 's!/var/www/html!\${APACHE_DOCUMENT_ROOT}!g' /etc/apache2/sites-available/000-default.conf \
    && sed -ri 's!/var/www/!\${APACHE_DOCUMENT_ROOT}!g' /etc/apache2/apache2.conf /etc/apache2/conf-available/*.conf

WORKDIR /var/www/edukongo-documents
COPY services/php-documents/src ./src
COPY services/php-documents/public ./public

EXPOSE 80
