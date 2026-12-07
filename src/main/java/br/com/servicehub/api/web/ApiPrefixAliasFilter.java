package br.com.servicehub.api.web;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletRequestWrapper;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;

/**
 * Alias de versionamento: o contrato do Mapa e da bancada de testes usa {@code /api/v1}, e a API
 * tambem responde em {@code /ServiceHub/v1} (prefixo adotado no projeto, docs/decisoes.md #7).
 * Este filtro reescreve {@code /api/v1/...} para {@code /ServiceHub/v1/...} antes do Spring Security
 * e do Spring MVC; assim as duas rotas passam pelas mesmas regras de seguranca e de negocio.
 */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE + 1)
public class ApiPrefixAliasFilter extends OncePerRequestFilter {

    static final String ALIAS = "/api/v1";
    static final String CANONICAL = "/ServiceHub/v1";
    static final String ORIGINAL_URI_ATTR = ApiPrefixAliasFilter.class.getName() + ".ORIGINAL_URI";

    /** Caminho que o cliente realmente chamou (usado no campo "instance" dos erros ProblemDetail). */
    public static String originalUri(HttpServletRequest request) {
        Object original = request.getAttribute(ORIGINAL_URI_ATTR);
        return original instanceof String value ? value : request.getRequestURI();
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String path = request.getRequestURI().substring(request.getContextPath().length());
        if (path.equals(ALIAS) || path.startsWith(ALIAS + "/")) {
            request.setAttribute(ORIGINAL_URI_ATTR, request.getRequestURI());
            chain.doFilter(new Rewritten(request, CANONICAL + path.substring(ALIAS.length())), response);
        } else {
            chain.doFilter(request, response);
        }
    }

    private static final class Rewritten extends HttpServletRequestWrapper {
        private final String path;

        Rewritten(HttpServletRequest request, String path) {
            super(request);
            this.path = path;
        }

        @Override
        public String getRequestURI() {
            return getContextPath() + path;
        }

        @Override
        public StringBuffer getRequestURL() {
            StringBuffer url = new StringBuffer();
            url.append(getScheme()).append("://").append(getServerName());
            int port = getServerPort();
            if (port > 0 && !(port == 80 && "http".equals(getScheme())) && !(port == 443 && "https".equals(getScheme()))) {
                url.append(':').append(port);
            }
            return url.append(getRequestURI());
        }

        @Override
        public String getServletPath() {
            return path;
        }

        @Override
        public String getPathInfo() {
            return null;
        }
    }
}
