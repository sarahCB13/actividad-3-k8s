# Registros de decisiones de arquitectura

## ADR 01 · GitOps pull-based

- **Contexto.** El clúster local necesita seguir los cambios de una rama remota.
- **Decisión.** CI publica la imagen y actualiza Git. Argo CD lee Git y reconcilia Kubernetes.
- **Consecuencias.** El clúster requiere salida a GitHub y GHCR. Git registra la versión deseada, CI opera sin kubeconfig y el rollback de dev parte de git revert.

## ADR 02 · GitHub Actions

- **Contexto.** El mismo repositorio aloja código, definiciones de entorno y automatización.
- **Decisión.** Ejecutar lint y pruebas en pull requests y push a main. Limitar la publicación y la escritura de Git a los jobs que las necesitan.
- **Consecuencias.** El registro usa GITHUB_TOKEN y las ejecuciones aparecen junto al código. Las reglas de main deben permitir la escritura automatizada en este repositorio académico.

## ADR 03 · kind

- **Contexto.** La demostración necesita un clúster local reproducible.
- **Decisión.** Usar un clúster kind de un nodo con Docker. Documentar minikube como alternativa.
- **Consecuencias.** Los servicios se abren con port-forward. La prueba cabe en una computadora y comparte el motor local de contenedores.

## ADR 04 · GHCR público

- **Contexto.** Los pods necesitan descargar imágenes publicadas por CI.
- **Decisión.** Publicar en ghcr.io/usuario/repositorio, en minúsculas, y habilitar acceso anónimo al paquete.
- **Consecuencias.** El clúster descarga sin imagePullSecrets. El dueño debe ajustar la visibilidad en la primera publicación y cualquier persona puede descargar las imágenes públicas.

## ADR 05 · Monorepo

- **Contexto.** El ejercicio evalúa código, chart, automatización y evidencia.
- **Decisión.** Mantenerlos en un repositorio y separar los valores de dev y prod.
- **Consecuencias.** Un único historial facilita relacionar cada cambio de código con su despliegue. Para producción se pueden separar el código y GitOps con permisos de escritura independientes.

## ADR 06 · Etiqueta por SHA

- **Contexto.** Cada pod debe identificar el código de su imagen.
- **Decisión.** Publicar sha- seguido de siete hexadecimales del commit e incluir el SHA completo en el label OCI. APP_VERSION replica el tag aplicado.
- **Consecuencias.** La demostración puede correlacionar contenedor, commit y respuesta HTTP. La recuperación requiere conservar en GHCR las versiones que sirvieron previamente.

## ADR 07 · Sincronización manual de prod

- **Contexto.** Una versión aceptable en dev requiere una revisión antes de aplicarse a prod.
- **Decisión.** Copiar manualmente el tag con workflow_dispatch y aplicar la revisión mediante Sync de Argo CD.
- **Consecuencias.** El operador puede revisar el diff y mantener una versión estable mientras dev avanza. Prod aplica la revisión de Git aprobada, incluidas las demás modificaciones deseadas visibles en el diff.
