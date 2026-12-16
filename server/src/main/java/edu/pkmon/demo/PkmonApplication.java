package edu.pkmon.demo;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.builder.SpringApplicationBuilder;
import org.springframework.boot.web.servlet.support.SpringBootServletInitializer;

// 继承 SpringBootServletInitializer：jar 直接 java -jar 运行不受影响；
// 打 war 部署到外部 Tomcat 10+（Jakarta EE）时由容器经 configure() 启动同一应用。
@SpringBootApplication
public class PkmonApplication extends SpringBootServletInitializer {
    public static void main(String[] args) { SpringApplication.run(PkmonApplication.class, args); }

    @Override
    protected SpringApplicationBuilder configure(SpringApplicationBuilder builder) {
        return builder.sources(PkmonApplication.class);
    }
}
