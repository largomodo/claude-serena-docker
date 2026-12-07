# CLAUDE.md

Configuration files copied into the Docker image as golden-master templates.

## Index

| File                          | Contents (WHAT)                                                                                         | Read When (WHEN)                                                         |
| ----------------------------- | ------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------ |
| `serena_config.java.yml`      | Serena v2 config for java, java-docker and java-angular; v2 keys only: REPL interface, dashboard on 0.0.0.0 without auto-open, /workspace trusted, ls_specific_settings.java (upstream JDTLS at /opt/jdtls, Lombok /opt/lombok/lombok.jar, 2G heap); project data placed under the harness state folder through the @HARNESS_STATE_DIR@ placeholder substituted by init-workspace.sh at container start, i.e. .<harness>project/serena (project_serena_folder_location), plus java-angular comments on the SolidLSP-managed angular LS and its subsumption/npm-install caveats | Changing dashboard, trust or interface settings for the Java variants, changing java-angular LSP behavior or polyglot project caveats |
| `serena_config.cpp.yml`       | Serena v2 config for c, c-pico, c-kmod and arduino; auto keys plus ls_specific_settings.cpp.ls_path /usr/bin/clangd (apt clangd); project data placed under the harness state folder through the @HARNESS_STATE_DIR@ placeholder substituted by init-workspace.sh at container start, i.e. .<harness>project/serena (project_serena_folder_location) | Changing the C/C++ language-server path for the C variants               |
| `serena_config.auto.yml`      | Serena v2 config for every other variant (68k, gowin, kicad, image-dev, x86, snes, android; x86/snes/android create no project, so no language server starts); project data placed under the harness state folder through the @HARNESS_STATE_DIR@ placeholder substituted by init-workspace.sh at container start, i.e. .<harness>project/serena (project_serena_folder_location) | Changing dashboard, trust or interface settings for the remaining variants |
