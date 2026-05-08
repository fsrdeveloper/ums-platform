package com.ums.auth.config;

import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.PathMatchConfigurer;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/**
 * Allows Spring MVC to handle dot-containing paths like /.well-known/jwks.json.
 * Without this, Spring treats the path as a static resource request and returns 404.
 */
@Configuration
public class WebMvcConfig implements WebMvcConfigurer {

    @Override
    public void configurePathMatch(PathMatchConfigurer configurer) {
        // Allow controller mappings to handle paths with dots (e.g. /.well-known/jwks.json)
        configurer.setUseRegisteredSuffixPatternMatch(false);
    }
}
