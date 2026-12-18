// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

// Code generated from semantic convention specification. DO NOT EDIT.

module semconv

import "go.opentelemetry.io/otel/attribute"

// The web browser in which the application represented by the resource is
// running. The `browser.*` attributes MUST be used only for resources that
// represent applications running in a web browser (regardless of whether
// running on a mobile or desktop device).
// BrowserBrandsKey is the attribute Key conforming to the "browser.brands"
// semantic conventions. It represents the array of brand name and version
// separated by a space
//
// Type: string[]
// RequirementLevel: Optional
// Stability: stable
// Examples: ' Not A;Brand 99', 'Chromium 99', 'Chrome 99'
// Note: This value is intended to be taken from the [UA client hints
// API](https://wicg.github.io/ua-client-hints/#interface)
// (`navigator.userAgentData.brands`).
export const BROWSER_BRANDS_KEY = ("browser.brands" as attribute::Key)
// BrowserPlatformKey is the attribute Key conforming to the
// "browser.platform" semantic conventions. It represents the platform on
// which the browser is running
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'Windows', 'macOS', 'Android'
// Note: This value is intended to be taken from the [UA client hints
// API](https://wicg.github.io/ua-client-hints/#interface)
// (`navigator.userAgentData.platform`). If unavailable, the legacy
// `navigator.platform` API SHOULD NOT be used instead and this attribute
// SHOULD be left unset in order for the values to be consistent.
// The list of possible values is defined in the [W3C User-Agent Client
// Hints
// specification](https://wicg.github.io/ua-client-hints/#sec-ch-ua-platform).
// Note that some (but not all) of these values can overlap with values in
// the [`os.type` and `os.name` attributes](./os.md). However, for
// consistency, the values in the `browser.platform` attribute should
// capture the exact value that the user agent provides.
export const BROWSER_PLATFORM_KEY = ("browser.platform" as attribute::Key)
// BrowserMobileKey is the attribute Key conforming to the "browser.mobile"
// semantic conventions. It represents a boolean that is true if the
// browser is running on a mobile device
//
// Type: boolean
// RequirementLevel: Optional
// Stability: stable
// Note: This value is intended to be taken from the [UA client hints
// API](https://wicg.github.io/ua-client-hints/#interface)
// (`navigator.userAgentData.mobile`). If unavailable, this attribute
// SHOULD be left unset.
export const BROWSER_MOBILE_KEY = ("browser.mobile" as attribute::Key)
// BrowserUserAgentKey is the attribute Key conforming to the
// "browser.user_agent" semantic conventions. It represents the full
// user-agent string provided by the browser
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)
// AppleWebKit/537.36 (KHTML, '
//  'like Gecko) Chrome/95.0.4638.54 Safari/537.36'
// Note: The user-agent value SHOULD be provided only from browsers that do
// not have a mechanism to retrieve brands and platform individually from
// the User-Agent Client Hints API. To retrieve the value, the legacy
// `navigator.userAgent` API can be used.
export const BROWSER_USER_AGENT_KEY = ("browser.user_agent" as attribute::Key)
// BrowserLanguageKey is the attribute Key conforming to the
// "browser.language" semantic conventions. It represents the preferred
// language of the user using the browser
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'en', 'en-US', 'fr', 'fr-FR'
// Note: This value is intended to be taken from the Navigator API
// `navigator.language`.
export const BROWSER_LANGUAGE_KEY = ("browser.language" as attribute::Key)

// BrowserBrands returns an attribute KeyValue conforming to the
// "browser.brands" semantic conventions. It represents the array of brand name
// and version separated by a space
export function browser_brands(val: [string]...) -> attribute::KeyValue {
    return BROWSER_BRANDS_KEY.string_slice(val)
}

// BrowserPlatform returns an attribute KeyValue conforming to the
// "browser.platform" semantic conventions. It represents the platform on which
// the browser is running
export function browser_platform(val: string) -> attribute::KeyValue {
    return BROWSER_PLATFORM_KEY.string(val)
}

// BrowserMobile returns an attribute KeyValue conforming to the
// "browser.mobile" semantic conventions. It represents a boolean that is true
// if the browser is running on a mobile device
export function browser_mobile(val: boolean) -> attribute::KeyValue {
    return BROWSER_MOBILE_KEY.bool(val)
}

// BrowserUserAgent returns an attribute KeyValue conforming to the
// "browser.user_agent" semantic conventions. It represents the full user-agent
// string provided by the browser
export function browser_user_agent(val: string) -> attribute::KeyValue {
    return BROWSER_USER_AGENT_KEY.string(val)
}

// BrowserLanguage returns an attribute KeyValue conforming to the
// "browser.language" semantic conventions. It represents the preferred
// language of the user using the browser
export function browser_language(val: string) -> attribute::KeyValue {
    return BROWSER_LANGUAGE_KEY.string(val)
}

// A cloud environment (e.g. GCP, Azure, AWS)
// CloudProviderKey is the attribute Key conforming to the "cloud.provider"
// semantic conventions. It represents the name of the cloud provider.
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
export const CLOUD_PROVIDER_KEY = ("cloud.provider" as attribute::Key)
// CloudAccountIDKey is the attribute Key conforming to the
// "cloud.account.id" semantic conventions. It represents the cloud account
// ID the resource is assigned to.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '111111111111', 'opentelemetry'
export const CLOUD_ACCOUNT_ID_KEY = ("cloud.account.id" as attribute::Key)
// CloudRegionKey is the attribute Key conforming to the "cloud.region"
// semantic conventions. It represents the geographical region the resource
// is running.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'us-central1', 'us-east-1'
// Note: Refer to your provider's docs to see the available regions, for
// example [Alibaba Cloud
// regions](https://www.alibabacloud.com/help/doc-detail/40654.htm), [AWS
// regions](https://aws.amazon.com/about-aws/global-infrastructure/regions_az/),
// [Azure
// regions](https://azure.microsoft.com/en-us/global-infrastructure/geographies/),
// [Google Cloud regions](https://cloud.google.com/about/locations), or
// [Tencent Cloud
// regions](https://intl.cloud.tencent.com/document/product/213/6091).
export const CLOUD_REGION_KEY = ("cloud.region" as attribute::Key)
// CloudAvailabilityZoneKey is the attribute Key conforming to the
// "cloud.availability_zone" semantic conventions. It represents the cloud
// regions often have multiple, isolated locations known as zones to
// increase availability. Availability zone represents the zone where the
// resource is running.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'us-east-1c'
// Note: Availability zones are called "zones" on Alibaba Cloud and Google
// Cloud.
export const CLOUD_AVAILABILITY_ZONE_KEY = ("cloud.availability_zone" as attribute::Key)
// CloudPlatformKey is the attribute Key conforming to the "cloud.platform"
// semantic conventions. It represents the cloud platform in use.
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
// Note: The prefix of the service SHOULD match the one specified in
// `cloud.provider`.
export const CLOUD_PLATFORM_KEY = ("cloud.platform" as attribute::Key)

// Alibaba Cloud
export let cloud_provider_alibaba_cloud = CLOUD_PROVIDER_KEY.string("alibaba_cloud")
// Amazon Web Services
export let cloud_provider_aws = CLOUD_PROVIDER_KEY.string("aws")
// Microsoft Azure
export let cloud_provider_azure = CLOUD_PROVIDER_KEY.string("azure")
// Google Cloud Platform
export let cloud_provider_gcp = CLOUD_PROVIDER_KEY.string("gcp")
// IBM Cloud
export let cloud_provider_ibm_cloud = CLOUD_PROVIDER_KEY.string("ibm_cloud")
// Tencent Cloud
export let cloud_provider_tencent_cloud = CLOUD_PROVIDER_KEY.string("tencent_cloud")

// Alibaba Cloud Elastic Compute Service
export let cloud_platform_alibaba_cloud_ecs = CLOUD_PLATFORM_KEY.string("alibaba_cloud_ecs")
// Alibaba Cloud Function Compute
export let cloud_platform_alibaba_cloud_fc = CLOUD_PLATFORM_KEY.string("alibaba_cloud_fc")
// Red Hat OpenShift on Alibaba Cloud
export let cloud_platform_alibaba_cloud_openshift = CLOUD_PLATFORM_KEY.string("alibaba_cloud_openshift")
// AWS Elastic Compute Cloud
export let cloud_platform_awsec2 = CLOUD_PLATFORM_KEY.string("aws_ec2")
// AWS Elastic Container Service
export let cloud_platform_awsecs = CLOUD_PLATFORM_KEY.string("aws_ecs")
// AWS Elastic Kubernetes Service
export let cloud_platform_awseks = CLOUD_PLATFORM_KEY.string("aws_eks")
// AWS Lambda
export let cloud_platform_aws_lambda = CLOUD_PLATFORM_KEY.string("aws_lambda")
// AWS Elastic Beanstalk
export let cloud_platform_aws_elastic_beanstalk = CLOUD_PLATFORM_KEY.string("aws_elastic_beanstalk")
// AWS App Runner
export let cloud_platform_aws_app_runner = CLOUD_PLATFORM_KEY.string("aws_app_runner")
// Red Hat OpenShift on AWS (ROSA)
export let cloud_platform_aws_openshift = CLOUD_PLATFORM_KEY.string("aws_openshift")
// Azure Virtual Machines
export let cloud_platform_azure_vm = CLOUD_PLATFORM_KEY.string("azure_vm")
// Azure Container Instances
export let cloud_platform_azure_container_instances = CLOUD_PLATFORM_KEY.string("azure_container_instances")
// Azure Kubernetes Service
export let cloud_platform_azure_aks = CLOUD_PLATFORM_KEY.string("azure_aks")
// Azure Functions
export let cloud_platform_azure_functions = CLOUD_PLATFORM_KEY.string("azure_functions")
// Azure App Service
export let cloud_platform_azure_app_service = CLOUD_PLATFORM_KEY.string("azure_app_service")
// Azure Red Hat OpenShift
export let cloud_platform_azure_openshift = CLOUD_PLATFORM_KEY.string("azure_openshift")
// Google Cloud Compute Engine (GCE)
export let cloud_platform_gcp_compute_engine = CLOUD_PLATFORM_KEY.string("gcp_compute_engine")
// Google Cloud Run
export let cloud_platform_gcp_cloud_run = CLOUD_PLATFORM_KEY.string("gcp_cloud_run")
// Google Cloud Kubernetes Engine (GKE)
export let cloud_platform_gcp_kubernetes_engine = CLOUD_PLATFORM_KEY.string("gcp_kubernetes_engine")
// Google Cloud Functions (GCF)
export let cloud_platform_gcp_cloud_functions = CLOUD_PLATFORM_KEY.string("gcp_cloud_functions")
// Google Cloud App Engine (GAE)
export let cloud_platform_gcp_app_engine = CLOUD_PLATFORM_KEY.string("gcp_app_engine")
// Red Hat OpenShift on Google Cloud
export let cloud_platform_google_cloud_openshift = CLOUD_PLATFORM_KEY.string("google_cloud_openshift")
// Red Hat OpenShift on IBM Cloud
export let cloud_platform_ibm_cloud_openshift = CLOUD_PLATFORM_KEY.string("ibm_cloud_openshift")
// Tencent Cloud Cloud Virtual Machine (CVM)
export let cloud_platform_tencent_cloud_cvm = CLOUD_PLATFORM_KEY.string("tencent_cloud_cvm")
// Tencent Cloud Elastic Kubernetes Service (EKS)
export let cloud_platform_tencent_cloud_eks = CLOUD_PLATFORM_KEY.string("tencent_cloud_eks")
// Tencent Cloud Serverless Cloud Function (SCF)
export let cloud_platform_tencent_cloud_scf = CLOUD_PLATFORM_KEY.string("tencent_cloud_scf")

// CloudAccountID returns an attribute KeyValue conforming to the
// "cloud.account.id" semantic conventions. It represents the cloud account ID
// the resource is assigned to.
export function cloud_account_id(val: string) -> attribute::KeyValue {
    return CLOUD_ACCOUNT_ID_KEY.string(val)
}

// CloudRegion returns an attribute KeyValue conforming to the
// "cloud.region" semantic conventions. It represents the geographical region
// the resource is running.
export function cloud_region(val: string) -> attribute::KeyValue {
    return CLOUD_REGION_KEY.string(val)
}

// CloudAvailabilityZone returns an attribute KeyValue conforming to the
// "cloud.availability_zone" semantic conventions. It represents the cloud
// regions often have multiple, isolated locations known as zones to increase
// availability. Availability zone represents the zone where the resource is
// running.
export function cloud_availability_zone(val: string) -> attribute::KeyValue {
    return CLOUD_AVAILABILITY_ZONE_KEY.string(val)
}

// Resources used by AWS Elastic Container Service (ECS).
// AWSECSContainerARNKey is the attribute Key conforming to the
// "aws.ecs.container.arn" semantic conventions. It represents the Amazon
// Resource Name (ARN) of an [ECS container
// instance](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/ECS_instances.html).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples:
// 'arn:aws:ecs:us-west-1:123456789123:container/32624152-9086-4f0e-acae-1a75b14fe4d9'
export const AWSECS_CONTAINER_ARN_KEY = ("aws.ecs.container.arn" as attribute::Key)
// AWSECSClusterARNKey is the attribute Key conforming to the
// "aws.ecs.cluster.arn" semantic conventions. It represents the ARN of an
// [ECS
// cluster](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/clusters.html).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'arn:aws:ecs:us-west-2:123456789123:cluster/my-cluster'
export const AWSECS_CLUSTER_ARN_KEY = ("aws.ecs.cluster.arn" as attribute::Key)
// AWSECSLaunchtypeKey is the attribute Key conforming to the
// "aws.ecs.launchtype" semantic conventions. It represents the [launch
// type](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/launch_types.html)
// for an ECS task.
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
export const AWSECS_LAUNCHTYPE_KEY = ("aws.ecs.launchtype" as attribute::Key)
// AWSECSTaskARNKey is the attribute Key conforming to the
// "aws.ecs.task.arn" semantic conventions. It represents the ARN of an
// [ECS task
// definition](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task_definitions.html).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples:
// 'arn:aws:ecs:us-west-1:123456789123:task/10838bed-421f-43ef-870a-f43feacbbb5b'
export const AWSECS_TASK_ARN_KEY = ("aws.ecs.task.arn" as attribute::Key)
// AWSECSTaskFamilyKey is the attribute Key conforming to the
// "aws.ecs.task.family" semantic conventions. It represents the task
// definition family this task definition is a member of.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'opentelemetry-family'
export const AWSECS_TASK_FAMILY_KEY = ("aws.ecs.task.family" as attribute::Key)
// AWSECSTaskRevisionKey is the attribute Key conforming to the
// "aws.ecs.task.revision" semantic conventions. It represents the revision
// for this task definition.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '8', '26'
export const AWSECS_TASK_REVISION_KEY = ("aws.ecs.task.revision" as attribute::Key)

// ec2
export let awsecs_launchtype_ec2 = AWSECS_LAUNCHTYPE_KEY.string("ec2")
// fargate
export let awsecs_launchtype_fargate = AWSECS_LAUNCHTYPE_KEY.string("fargate")

// AWSECSContainerARN returns an attribute KeyValue conforming to the
// "aws.ecs.container.arn" semantic conventions. It represents the Amazon
// Resource Name (ARN) of an [ECS container
// instance](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/ECS_instances.html).
export function awsecs_container_arn(val: string) -> attribute::KeyValue {
    return AWSECS_CONTAINER_ARN_KEY.string(val)
}

// AWSECSClusterARN returns an attribute KeyValue conforming to the
// "aws.ecs.cluster.arn" semantic conventions. It represents the ARN of an [ECS
// cluster](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/clusters.html).
export function awsecs_cluster_arn(val: string) -> attribute::KeyValue {
    return AWSECS_CLUSTER_ARN_KEY.string(val)
}

// AWSECSTaskARN returns an attribute KeyValue conforming to the
// "aws.ecs.task.arn" semantic conventions. It represents the ARN of an [ECS
// task
// definition](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task_definitions.html).
export function awsecs_task_arn(val: string) -> attribute::KeyValue {
    return AWSECS_TASK_ARN_KEY.string(val)
}

// AWSECSTaskFamily returns an attribute KeyValue conforming to the
// "aws.ecs.task.family" semantic conventions. It represents the task
// definition family this task definition is a member of.
export function awsecs_task_family(val: string) -> attribute::KeyValue {
    return AWSECS_TASK_FAMILY_KEY.string(val)
}

// AWSECSTaskRevision returns an attribute KeyValue conforming to the
// "aws.ecs.task.revision" semantic conventions. It represents the revision for
// this task definition.
export function awsecs_task_revision(val: string) -> attribute::KeyValue {
    return AWSECS_TASK_REVISION_KEY.string(val)
}

// Resources used by AWS Elastic Kubernetes Service (EKS).
// AWSEKSClusterARNKey is the attribute Key conforming to the
// "aws.eks.cluster.arn" semantic conventions. It represents the ARN of an
// EKS cluster.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'arn:aws:ecs:us-west-2:123456789123:cluster/my-cluster'
export const AWSEKS_CLUSTER_ARN_KEY = ("aws.eks.cluster.arn" as attribute::Key)

// AWSEKSClusterARN returns an attribute KeyValue conforming to the
// "aws.eks.cluster.arn" semantic conventions. It represents the ARN of an EKS
// cluster.
export function awseks_cluster_arn(val: string) -> attribute::KeyValue {
    return AWSEKS_CLUSTER_ARN_KEY.string(val)
}

// Resources specific to Amazon Web Services.
// AWSLogGroupNamesKey is the attribute Key conforming to the
// "aws.log.group.names" semantic conventions. It represents the name(s) of
// the AWS log group(s) an application is writing to.
//
// Type: string[]
// RequirementLevel: Optional
// Stability: stable
// Examples: '/aws/lambda/my-function', 'opentelemetry-service'
// Note: Multiple log groups must be supported for cases like
// multi-container applications, where a single application has sidecar
// containers, and each write to their own log group.
export const AWS_LOG_GROUP_NAMES_KEY = ("aws.log.group.names" as attribute::Key)
// AWSLogGroupARNsKey is the attribute Key conforming to the
// "aws.log.group.arns" semantic conventions. It represents the Amazon
// Resource Name(s) (ARN) of the AWS log group(s).
//
// Type: string[]
// RequirementLevel: Optional
// Stability: stable
// Examples:
// 'arn:aws:logs:us-west-1:123456789012:log-group:/aws/my/group:*'
// Note: See the [log group ARN format
// documentation](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/iam-access-control-overview-cwl.html#CWL_ARN_Format).
export const AWS_LOG_GROUP_AR_NS_KEY = ("aws.log.group.arns" as attribute::Key)
// AWSLogStreamNamesKey is the attribute Key conforming to the
// "aws.log.stream.names" semantic conventions. It represents the name(s)
// of the AWS log stream(s) an application is writing to.
//
// Type: string[]
// RequirementLevel: Optional
// Stability: stable
// Examples: 'logs/main/10838bed-421f-43ef-870a-f43feacbbb5b'
export const AWS_LOG_STREAM_NAMES_KEY = ("aws.log.stream.names" as attribute::Key)
// AWSLogStreamARNsKey is the attribute Key conforming to the
// "aws.log.stream.arns" semantic conventions. It represents the ARN(s) of
// the AWS log stream(s).
//
// Type: string[]
// RequirementLevel: Optional
// Stability: stable
// Examples:
// 'arn:aws:logs:us-west-1:123456789012:log-group:/aws/my/group:log-stream:logs/main/10838bed-421f-43ef-870a-f43feacbbb5b'
// Note: See the [log stream ARN format
// documentation](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/iam-access-control-overview-cwl.html#CWL_ARN_Format).
// One log group can contain several log streams, so these ARNs necessarily
// identify both a log group and a log stream.
export const AWS_LOG_STREAM_AR_NS_KEY = ("aws.log.stream.arns" as attribute::Key)

// AWSLogGroupNames returns an attribute KeyValue conforming to the
// "aws.log.group.names" semantic conventions. It represents the name(s) of the
// AWS log group(s) an application is writing to.
export function aws_log_group_names(val: [string]...) -> attribute::KeyValue {
    return AWS_LOG_GROUP_NAMES_KEY.string_slice(val)
}

// AWSLogGroupARNs returns an attribute KeyValue conforming to the
// "aws.log.group.arns" semantic conventions. It represents the Amazon Resource
// Name(s) (ARN) of the AWS log group(s).
export function aws_log_group_ar_ns(val: [string]...) -> attribute::KeyValue {
    return AWS_LOG_GROUP_AR_NS_KEY.string_slice(val)
}

// AWSLogStreamNames returns an attribute KeyValue conforming to the
// "aws.log.stream.names" semantic conventions. It represents the name(s) of
// the AWS log stream(s) an application is writing to.
export function aws_log_stream_names(val: [string]...) -> attribute::KeyValue {
    return AWS_LOG_STREAM_NAMES_KEY.string_slice(val)
}

// AWSLogStreamARNs returns an attribute KeyValue conforming to the
// "aws.log.stream.arns" semantic conventions. It represents the ARN(s) of the
// AWS log stream(s).
export function aws_log_stream_ar_ns(val: [string]...) -> attribute::KeyValue {
    return AWS_LOG_STREAM_AR_NS_KEY.string_slice(val)
}

// A container instance.
// ContainerNameKey is the attribute Key conforming to the "container.name"
// semantic conventions. It represents the container name used by container
// runtime.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'opentelemetry-autoconf'
export const CONTAINER_NAME_KEY = ("container.name" as attribute::Key)
// ContainerIDKey is the attribute Key conforming to the "container.id"
// semantic conventions. It represents the container ID. Usually a UUID, as
// for example used to [identify Docker
// containers](https://docs.docker.com/engine/reference/run/#container-identification).
// The UUID might be abbreviated.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'a3bf90e006b2'
export const CONTAINER_ID_KEY = ("container.id" as attribute::Key)
// ContainerRuntimeKey is the attribute Key conforming to the
// "container.runtime" semantic conventions. It represents the container
// runtime managing this container.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'docker', 'containerd', 'rkt'
export const CONTAINER_RUNTIME_KEY = ("container.runtime" as attribute::Key)
// ContainerImageNameKey is the attribute Key conforming to the
// "container.image.name" semantic conventions. It represents the name of
// the image the container was built on.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'gcr.io/opentelemetry/operator'
export const CONTAINER_IMAGE_NAME_KEY = ("container.image.name" as attribute::Key)
// ContainerImageTagKey is the attribute Key conforming to the
// "container.image.tag" semantic conventions. It represents the container
// image tag.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '0.1'
export const CONTAINER_IMAGE_TAG_KEY = ("container.image.tag" as attribute::Key)

// ContainerName returns an attribute KeyValue conforming to the
// "container.name" semantic conventions. It represents the container name used
// by container runtime.
export function container_name(val: string) -> attribute::KeyValue {
    return CONTAINER_NAME_KEY.string(val)
}

// ContainerID returns an attribute KeyValue conforming to the
// "container.id" semantic conventions. It represents the container ID. Usually
// a UUID, as for example used to [identify Docker
// containers](https://docs.docker.com/engine/reference/run/#container-identification).
// The UUID might be abbreviated.
export function container_id(val: string) -> attribute::KeyValue {
    return CONTAINER_ID_KEY.string(val)
}

// ContainerRuntime returns an attribute KeyValue conforming to the
// "container.runtime" semantic conventions. It represents the container
// runtime managing this container.
export function container_runtime(val: string) -> attribute::KeyValue {
    return CONTAINER_RUNTIME_KEY.string(val)
}

// ContainerImageName returns an attribute KeyValue conforming to the
// "container.image.name" semantic conventions. It represents the name of the
// image the container was built on.
export function container_image_name(val: string) -> attribute::KeyValue {
    return CONTAINER_IMAGE_NAME_KEY.string(val)
}

// ContainerImageTag returns an attribute KeyValue conforming to the
// "container.image.tag" semantic conventions. It represents the container
// image tag.
export function container_image_tag(val: string) -> attribute::KeyValue {
    return CONTAINER_IMAGE_TAG_KEY.string(val)
}

// The software deployment.
// DeploymentEnvironmentKey is the attribute Key conforming to the
// "deployment.environment" semantic conventions. It represents the name of
// the [deployment
// environment](https://en.wikipedia.org/wiki/Deployment_environment) (aka
// deployment tier).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'staging', 'production'
export const DEPLOYMENT_ENVIRONMENT_KEY = ("deployment.environment" as attribute::Key)

// DeploymentEnvironment returns an attribute KeyValue conforming to the
// "deployment.environment" semantic conventions. It represents the name of the
// [deployment
// environment](https://en.wikipedia.org/wiki/Deployment_environment) (aka
// deployment tier).
export function deployment_environment(val: string) -> attribute::KeyValue {
    return DEPLOYMENT_ENVIRONMENT_KEY.string(val)
}

// The device on which the process represented by this resource is running.
// DeviceIDKey is the attribute Key conforming to the "device.id" semantic
// conventions. It represents a unique identifier representing the device
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '2ab2916d-a51f-4ac8-80ee-45ac31a28092'
// Note: The device identifier MUST only be defined using the values
// outlined below. This value is not an advertising identifier and MUST NOT
// be used as such. On iOS (Swift or Objective-C), this value MUST be equal
// to the [vendor
// identifier](https://developer.apple.com/documentation/uikit/uidevice/1620059-identifierforvendor).
// On Android (Java or Kotlin), this value MUST be equal to the Firebase
// Installation ID or a globally unique UUID which is persisted across
// sessions in your application. More information can be found
// [here](https://developer.android.com/training/articles/user-data-ids) on
// best practices and exact implementation details. Caution should be taken
// when storing personal data or anything which can identify a user. GDPR
// and data protection laws may apply, ensure you do your own due
// diligence.
export const DEVICE_ID_KEY = ("device.id" as attribute::Key)
// DeviceModelIdentifierKey is the attribute Key conforming to the
// "device.model.identifier" semantic conventions. It represents the model
// identifier for the device
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'iPhone3,4', 'SM-G920F'
// Note: It's recommended this value represents a machine readable version
// of the model identifier rather than the market or consumer-friendly name
// of the device.
export const DEVICE_MODEL_IDENTIFIER_KEY = ("device.model.identifier" as attribute::Key)
// DeviceModelNameKey is the attribute Key conforming to the
// "device.model.name" semantic conventions. It represents the marketing
// name for the device model
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'iPhone 6s Plus', 'Samsung Galaxy S6'
// Note: It's recommended this value represents a human readable version of
// the device model rather than a machine readable alternative.
export const DEVICE_MODEL_NAME_KEY = ("device.model.name" as attribute::Key)
// DeviceManufacturerKey is the attribute Key conforming to the
// "device.manufacturer" semantic conventions. It represents the name of
// the device manufacturer
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'Apple', 'Samsung'
// Note: The Android OS provides this field via
// [Build](https://developer.android.com/reference/android/os/Build#MANUFACTURER).
// iOS apps SHOULD hardcode the value `Apple`.
export const DEVICE_MANUFACTURER_KEY = ("device.manufacturer" as attribute::Key)

// DeviceID returns an attribute KeyValue conforming to the "device.id"
// semantic conventions. It represents a unique identifier representing the
// device
export function device_id(val: string) -> attribute::KeyValue {
    return DEVICE_ID_KEY.string(val)
}

// DeviceModelIdentifier returns an attribute KeyValue conforming to the
// "device.model.identifier" semantic conventions. It represents the model
// identifier for the device
export function device_model_identifier(val: string) -> attribute::KeyValue {
    return DEVICE_MODEL_IDENTIFIER_KEY.string(val)
}

// DeviceModelName returns an attribute KeyValue conforming to the
// "device.model.name" semantic conventions. It represents the marketing name
// for the device model
export function device_model_name(val: string) -> attribute::KeyValue {
    return DEVICE_MODEL_NAME_KEY.string(val)
}

// DeviceManufacturer returns an attribute KeyValue conforming to the
// "device.manufacturer" semantic conventions. It represents the name of the
// device manufacturer
export function device_manufacturer(val: string) -> attribute::KeyValue {
    return DEVICE_MANUFACTURER_KEY.string(val)
}

// A serverless instance.
// FaaSNameKey is the attribute Key conforming to the "faas.name" semantic
// conventions. It represents the name of the single function that this
// runtime instance executes.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: 'my-function', 'myazurefunctionapp/some-function-name'
// Note: This is the name of the function as configured/deployed on the
// FaaS
// platform and is usually different from the name of the callback
// function (which may be stored in the
// [`code.namespace`/`code.function`](../../trace/semantic_conventions/span-general.md#source-code-attributes)
// span attributes).
//
// For some cloud providers, the above definition is ambiguous. The
// following
// definition of function name MUST be used for this attribute
// (and consequently the span name) for the listed cloud
// providers/products:
//
// * **Azure:**  The full name `<FUNCAPP>/<FUNC>`, i.e., function app name
//   followed by a forward slash followed by the function name (this form
//   can also be seen in the resource JSON for the function).
//   This means that a span attribute MUST be used, as an Azure function
//   app can host multiple functions that would usually share
//   a TracerProvider (see also the `faas.id` attribute).
export const FAA_S_NAME_KEY = ("faas.name" as attribute::Key)
// FaaSIDKey is the attribute Key conforming to the "faas.id" semantic
// conventions. It represents the unique ID of the single function that
// this runtime instance executes.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'arn:aws:lambda:us-west-2:123456789012:function:my-function'
// Note: On some cloud providers, it may not be possible to determine the
// full ID at startup,
// so consider setting `faas.id` as a span attribute instead.
//
// The exact value to use for `faas.id` depends on the cloud provider:
//
// * **AWS Lambda:** The function
// [ARN](https://docs.aws.amazon.com/general/latest/gr/aws-arns-and-namespaces.html).
//   Take care not to use the "invoked ARN" directly but replace any
//   [alias
// suffix](https://docs.aws.amazon.com/lambda/latest/dg/configuration-aliases.html)
//   with the resolved function version, as the same runtime instance may
// be invokable with
//   multiple different aliases.
// * **GCP:** The [URI of the
// resource](https://cloud.google.com/iam/docs/full-resource-names)
// * **Azure:** The [Fully Qualified Resource
// ID](https://docs.microsoft.com/en-us/rest/api/resources/resources/get-by-id)
// of the invoked function,
//   *not* the function app, having the form
// `/subscriptions/<SUBSCIPTION_GUID>/resourceGroups/<RG>/providers/Microsoft.Web/sites/<FUNCAPP>/functions/<FUNC>`.
//   This means that a span attribute MUST be used, as an Azure function
// app can host multiple functions that would usually share
//   a TracerProvider.
export const FAA_SID_KEY = ("faas.id" as attribute::Key)
// FaaSVersionKey is the attribute Key conforming to the "faas.version"
// semantic conventions. It represents the immutable version of the
// function being executed.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '26', 'pinkfroid-00002'
// Note: Depending on the cloud provider and platform, use:
//
// * **AWS Lambda:** The [function
// version](https://docs.aws.amazon.com/lambda/latest/dg/configuration-versions.html)
//   (an integer represented as a decimal string).
// * **Google Cloud Run:** The
// [revision](https://cloud.google.com/run/docs/managing/revisions)
//   (i.e., the function name plus the revision suffix).
// * **Google Cloud Functions:** The value of the
//   [`K_REVISION` environment
// variable](https://cloud.google.com/functions/docs/env-var#runtime_environment_variables_set_automatically).
// * **Azure Functions:** Not applicable. Do not set this attribute.
export const FAA_S_VERSION_KEY = ("faas.version" as attribute::Key)
// FaaSInstanceKey is the attribute Key conforming to the "faas.instance"
// semantic conventions. It represents the execution environment ID as a
// string, that will be potentially reused for other invocations to the
// same function/function version.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '2021/06/28/[$LATEST]2f399eb14537447da05ab2a2e39309de'
// Note: * **AWS Lambda:** Use the (full) log stream name.
export const FAA_S_INSTANCE_KEY = ("faas.instance" as attribute::Key)
// FaaSMaxMemoryKey is the attribute Key conforming to the
// "faas.max_memory" semantic conventions. It represents the amount of
// memory available to the serverless function in MiB.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 128
// Note: It's recommended to set this attribute since e.g. too little
// memory can easily stop a Java AWS Lambda function from working
// correctly. On AWS Lambda, the environment variable
// `AWS_LAMBDA_FUNCTION_MEMORY_SIZE` provides this information.
export const FAA_S_MAX_MEMORY_KEY = ("faas.max_memory" as attribute::Key)

// FaaSName returns an attribute KeyValue conforming to the "faas.name"
// semantic conventions. It represents the name of the single function that
// this runtime instance executes.
export function faa_s_name(val: string) -> attribute::KeyValue {
    return FAA_S_NAME_KEY.string(val)
}

// FaaSID returns an attribute KeyValue conforming to the "faas.id" semantic
// conventions. It represents the unique ID of the single function that this
// runtime instance executes.
export function faa_sid(val: string) -> attribute::KeyValue {
    return FAA_SID_KEY.string(val)
}

// FaaSVersion returns an attribute KeyValue conforming to the
// "faas.version" semantic conventions. It represents the immutable version of
// the function being executed.
export function faa_s_version(val: string) -> attribute::KeyValue {
    return FAA_S_VERSION_KEY.string(val)
}

// FaaSInstance returns an attribute KeyValue conforming to the
// "faas.instance" semantic conventions. It represents the execution
// environment ID as a string, that will be potentially reused for other
// invocations to the same function/function version.
export function faa_s_instance(val: string) -> attribute::KeyValue {
    return FAA_S_INSTANCE_KEY.string(val)
}

// FaaSMaxMemory returns an attribute KeyValue conforming to the
// "faas.max_memory" semantic conventions. It represents the amount of memory
// available to the serverless function in MiB.
export function faa_s_max_memory(val: integer) -> attribute::KeyValue {
    return FAA_S_MAX_MEMORY_KEY.int(val)
}

// A host is defined as a general computing instance.
// HostIDKey is the attribute Key conforming to the "host.id" semantic
// conventions. It represents the unique host ID. For Cloud, this must be
// the instance_id assigned by the cloud provider. For non-containerized
// Linux systems, the `machine-id` located in `/etc/machine-id` or
// `/var/lib/dbus/machine-id` may be used.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'fdbf79e8af94cb7f9e8df36789187052'
export const HOST_ID_KEY = ("host.id" as attribute::Key)
// HostNameKey is the attribute Key conforming to the "host.name" semantic
// conventions. It represents the name of the host. On Unix systems, it may
// contain what the hostname command returns, or the fully qualified
// hostname, or another name specified by the user.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'opentelemetry-test'
export const HOST_NAME_KEY = ("host.name" as attribute::Key)
// HostTypeKey is the attribute Key conforming to the "host.type" semantic
// conventions. It represents the type of host. For Cloud, this must be the
// machine type.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'n1-standard-1'
export const HOST_TYPE_KEY = ("host.type" as attribute::Key)
// HostArchKey is the attribute Key conforming to the "host.arch" semantic
// conventions. It represents the CPU architecture the host system is
// running on.
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
export const HOST_ARCH_KEY = ("host.arch" as attribute::Key)
// HostImageNameKey is the attribute Key conforming to the
// "host.image.name" semantic conventions. It represents the name of the VM
// image or OS install the host was instantiated from.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'infra-ami-eks-worker-node-7d4ec78312', 'CentOS-8-x86_64-1905'
export const HOST_IMAGE_NAME_KEY = ("host.image.name" as attribute::Key)
// HostImageIDKey is the attribute Key conforming to the "host.image.id"
// semantic conventions. It represents the vM image ID. For Cloud, this
// value is from the provider.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'ami-07b06b442921831e5'
export const HOST_IMAGE_ID_KEY = ("host.image.id" as attribute::Key)
// HostImageVersionKey is the attribute Key conforming to the
// "host.image.version" semantic conventions. It represents the version
// string of the VM image as defined in [Version
// Attributes](README.md#version-attributes).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '0.1'
export const HOST_IMAGE_VERSION_KEY = ("host.image.version" as attribute::Key)

// AMD64
export let host_arch_amd64 = HOST_ARCH_KEY.string("amd64")
// ARM32
export let host_arch_arm32 = HOST_ARCH_KEY.string("arm32")
// ARM64
export let host_arch_arm64 = HOST_ARCH_KEY.string("arm64")
// Itanium
export let host_arch_ia64 = HOST_ARCH_KEY.string("ia64")
// 32-bit PowerPC
export let host_arch_ppc32 = HOST_ARCH_KEY.string("ppc32")
// 64-bit PowerPC
export let host_arch_ppc64 = HOST_ARCH_KEY.string("ppc64")
// IBM z/Architecture
export let host_arch_s390x = HOST_ARCH_KEY.string("s390x")
// 32-bit x86
export let host_arch_x86 = HOST_ARCH_KEY.string("x86")

// HostID returns an attribute KeyValue conforming to the "host.id" semantic
// conventions. It represents the unique host ID. For Cloud, this must be the
// instance_id assigned by the cloud provider. For non-containerized Linux
// systems, the `machine-id` located in `/etc/machine-id` or
// `/var/lib/dbus/machine-id` may be used.
export function host_id(val: string) -> attribute::KeyValue {
    return HOST_ID_KEY.string(val)
}

// HostName returns an attribute KeyValue conforming to the "host.name"
// semantic conventions. It represents the name of the host. On Unix systems,
// it may contain what the hostname command returns, or the fully qualified
// hostname, or another name specified by the user.
export function host_name(val: string) -> attribute::KeyValue {
    return HOST_NAME_KEY.string(val)
}

// HostType returns an attribute KeyValue conforming to the "host.type"
// semantic conventions. It represents the type of host. For Cloud, this must
// be the machine type.
export function host_type(val: string) -> attribute::KeyValue {
    return HOST_TYPE_KEY.string(val)
}

// HostImageName returns an attribute KeyValue conforming to the
// "host.image.name" semantic conventions. It represents the name of the VM
// image or OS install the host was instantiated from.
export function host_image_name(val: string) -> attribute::KeyValue {
    return HOST_IMAGE_NAME_KEY.string(val)
}

// HostImageID returns an attribute KeyValue conforming to the
// "host.image.id" semantic conventions. It represents the vM image ID. For
// Cloud, this value is from the provider.
export function host_image_id(val: string) -> attribute::KeyValue {
    return HOST_IMAGE_ID_KEY.string(val)
}

// HostImageVersion returns an attribute KeyValue conforming to the
// "host.image.version" semantic conventions. It represents the version string
// of the VM image as defined in [Version
// Attributes](README.md#version-attributes).
export function host_image_version(val: string) -> attribute::KeyValue {
    return HOST_IMAGE_VERSION_KEY.string(val)
}

// A Kubernetes Cluster.
// K8SClusterNameKey is the attribute Key conforming to the
// "k8s.cluster.name" semantic conventions. It represents the name of the
// cluster.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'opentelemetry-cluster'
export const K8_S_CLUSTER_NAME_KEY = ("k8s.cluster.name" as attribute::Key)

// K8SClusterName returns an attribute KeyValue conforming to the
// "k8s.cluster.name" semantic conventions. It represents the name of the
// cluster.
export function k8_s_cluster_name(val: string) -> attribute::KeyValue {
    return K8_S_CLUSTER_NAME_KEY.string(val)
}

// A Kubernetes Node object.
// K8SNodeNameKey is the attribute Key conforming to the "k8s.node.name"
// semantic conventions. It represents the name of the Node.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'node-1'
export const K8_S_NODE_NAME_KEY = ("k8s.node.name" as attribute::Key)
// K8SNodeUIDKey is the attribute Key conforming to the "k8s.node.uid"
// semantic conventions. It represents the UID of the Node.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '1eb3a0c6-0477-4080-a9cb-0cb7db65c6a2'
export const K8_S_NODE_UID_KEY = ("k8s.node.uid" as attribute::Key)

// K8SNodeName returns an attribute KeyValue conforming to the
// "k8s.node.name" semantic conventions. It represents the name of the Node.
export function k8_s_node_name(val: string) -> attribute::KeyValue {
    return K8_S_NODE_NAME_KEY.string(val)
}

// K8SNodeUID returns an attribute KeyValue conforming to the "k8s.node.uid"
// semantic conventions. It represents the UID of the Node.
export function k8_s_node_uid(val: string) -> attribute::KeyValue {
    return K8_S_NODE_UID_KEY.string(val)
}

// A Kubernetes Namespace.
// K8SNamespaceNameKey is the attribute Key conforming to the
// "k8s.namespace.name" semantic conventions. It represents the name of the
// namespace that the pod is running in.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'default'
export const K8_S_NAMESPACE_NAME_KEY = ("k8s.namespace.name" as attribute::Key)

// K8SNamespaceName returns an attribute KeyValue conforming to the
// "k8s.namespace.name" semantic conventions. It represents the name of the
// namespace that the pod is running in.
export function k8_s_namespace_name(val: string) -> attribute::KeyValue {
    return K8_S_NAMESPACE_NAME_KEY.string(val)
}

// A Kubernetes Pod object.
// K8SPodUIDKey is the attribute Key conforming to the "k8s.pod.uid"
// semantic conventions. It represents the UID of the Pod.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '275ecb36-5aa8-4c2a-9c47-d8bb681b9aff'
export const K8_S_POD_UID_KEY = ("k8s.pod.uid" as attribute::Key)
// K8SPodNameKey is the attribute Key conforming to the "k8s.pod.name"
// semantic conventions. It represents the name of the Pod.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'opentelemetry-pod-autoconf'
export const K8_S_POD_NAME_KEY = ("k8s.pod.name" as attribute::Key)

// K8SPodUID returns an attribute KeyValue conforming to the "k8s.pod.uid"
// semantic conventions. It represents the UID of the Pod.
export function k8_s_pod_uid(val: string) -> attribute::KeyValue {
    return K8_S_POD_UID_KEY.string(val)
}

// K8SPodName returns an attribute KeyValue conforming to the "k8s.pod.name"
// semantic conventions. It represents the name of the Pod.
export function k8_s_pod_name(val: string) -> attribute::KeyValue {
    return K8_S_POD_NAME_KEY.string(val)
}

// A container in a
// [PodTemplate](https://kubernetes.io/docs/concepts/workloads/pods/#pod-templates).
// K8SContainerNameKey is the attribute Key conforming to the
// "k8s.container.name" semantic conventions. It represents the name of the
// Container from Pod specification, must be unique within a Pod. Container
// runtime usually uses different globally unique name (`container.name`).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'redis'
export const K8_S_CONTAINER_NAME_KEY = ("k8s.container.name" as attribute::Key)
// K8SContainerRestartCountKey is the attribute Key conforming to the
// "k8s.container.restart_count" semantic conventions. It represents the
// number of times the container was restarted. This attribute can be used
// to identify a particular container (running or stopped) within a
// container spec.
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 0, 2
export const K8_S_CONTAINER_RESTART_COUNT_KEY = ("k8s.container.restart_count" as attribute::Key)

// K8SContainerName returns an attribute KeyValue conforming to the
// "k8s.container.name" semantic conventions. It represents the name of the
// Container from Pod specification, must be unique within a Pod. Container
// runtime usually uses different globally unique name (`container.name`).
export function k8_s_container_name(val: string) -> attribute::KeyValue {
    return K8_S_CONTAINER_NAME_KEY.string(val)
}

// K8SContainerRestartCount returns an attribute KeyValue conforming to the
// "k8s.container.restart_count" semantic conventions. It represents the number
// of times the container was restarted. This attribute can be used to identify
// a particular container (running or stopped) within a container spec.
export function k8_s_container_restart_count(val: integer) -> attribute::KeyValue {
    return K8_S_CONTAINER_RESTART_COUNT_KEY.int(val)
}

// A Kubernetes ReplicaSet object.
// K8SReplicaSetUIDKey is the attribute Key conforming to the
// "k8s.replicaset.uid" semantic conventions. It represents the UID of the
// ReplicaSet.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '275ecb36-5aa8-4c2a-9c47-d8bb681b9aff'
export const K8_S_REPLICA_SET_UID_KEY = ("k8s.replicaset.uid" as attribute::Key)
// K8SReplicaSetNameKey is the attribute Key conforming to the
// "k8s.replicaset.name" semantic conventions. It represents the name of
// the ReplicaSet.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'opentelemetry'
export const K8_S_REPLICA_SET_NAME_KEY = ("k8s.replicaset.name" as attribute::Key)

// K8SReplicaSetUID returns an attribute KeyValue conforming to the
// "k8s.replicaset.uid" semantic conventions. It represents the UID of the
// ReplicaSet.
export function k8_s_replica_set_uid(val: string) -> attribute::KeyValue {
    return K8_S_REPLICA_SET_UID_KEY.string(val)
}

// K8SReplicaSetName returns an attribute KeyValue conforming to the
// "k8s.replicaset.name" semantic conventions. It represents the name of the
// ReplicaSet.
export function k8_s_replica_set_name(val: string) -> attribute::KeyValue {
    return K8_S_REPLICA_SET_NAME_KEY.string(val)
}

// A Kubernetes Deployment object.
// K8SDeploymentUIDKey is the attribute Key conforming to the
// "k8s.deployment.uid" semantic conventions. It represents the UID of the
// Deployment.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '275ecb36-5aa8-4c2a-9c47-d8bb681b9aff'
export const K8_S_DEPLOYMENT_UID_KEY = ("k8s.deployment.uid" as attribute::Key)
// K8SDeploymentNameKey is the attribute Key conforming to the
// "k8s.deployment.name" semantic conventions. It represents the name of
// the Deployment.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'opentelemetry'
export const K8_S_DEPLOYMENT_NAME_KEY = ("k8s.deployment.name" as attribute::Key)

// K8SDeploymentUID returns an attribute KeyValue conforming to the
// "k8s.deployment.uid" semantic conventions. It represents the UID of the
// Deployment.
export function k8_s_deployment_uid(val: string) -> attribute::KeyValue {
    return K8_S_DEPLOYMENT_UID_KEY.string(val)
}

// K8SDeploymentName returns an attribute KeyValue conforming to the
// "k8s.deployment.name" semantic conventions. It represents the name of the
// Deployment.
export function k8_s_deployment_name(val: string) -> attribute::KeyValue {
    return K8_S_DEPLOYMENT_NAME_KEY.string(val)
}

// A Kubernetes StatefulSet object.
// K8SStatefulSetUIDKey is the attribute Key conforming to the
// "k8s.statefulset.uid" semantic conventions. It represents the UID of the
// StatefulSet.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '275ecb36-5aa8-4c2a-9c47-d8bb681b9aff'
export const K8_S_STATEFUL_SET_UID_KEY = ("k8s.statefulset.uid" as attribute::Key)
// K8SStatefulSetNameKey is the attribute Key conforming to the
// "k8s.statefulset.name" semantic conventions. It represents the name of
// the StatefulSet.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'opentelemetry'
export const K8_S_STATEFUL_SET_NAME_KEY = ("k8s.statefulset.name" as attribute::Key)

// K8SStatefulSetUID returns an attribute KeyValue conforming to the
// "k8s.statefulset.uid" semantic conventions. It represents the UID of the
// StatefulSet.
export function k8_s_stateful_set_uid(val: string) -> attribute::KeyValue {
    return K8_S_STATEFUL_SET_UID_KEY.string(val)
}

// K8SStatefulSetName returns an attribute KeyValue conforming to the
// "k8s.statefulset.name" semantic conventions. It represents the name of the
// StatefulSet.
export function k8_s_stateful_set_name(val: string) -> attribute::KeyValue {
    return K8_S_STATEFUL_SET_NAME_KEY.string(val)
}

// A Kubernetes DaemonSet object.
// K8SDaemonSetUIDKey is the attribute Key conforming to the
// "k8s.daemonset.uid" semantic conventions. It represents the UID of the
// DaemonSet.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '275ecb36-5aa8-4c2a-9c47-d8bb681b9aff'
export const K8_S_DAEMON_SET_UID_KEY = ("k8s.daemonset.uid" as attribute::Key)
// K8SDaemonSetNameKey is the attribute Key conforming to the
// "k8s.daemonset.name" semantic conventions. It represents the name of the
// DaemonSet.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'opentelemetry'
export const K8_S_DAEMON_SET_NAME_KEY = ("k8s.daemonset.name" as attribute::Key)

// K8SDaemonSetUID returns an attribute KeyValue conforming to the
// "k8s.daemonset.uid" semantic conventions. It represents the UID of the
// DaemonSet.
export function k8_s_daemon_set_uid(val: string) -> attribute::KeyValue {
    return K8_S_DAEMON_SET_UID_KEY.string(val)
}

// K8SDaemonSetName returns an attribute KeyValue conforming to the
// "k8s.daemonset.name" semantic conventions. It represents the name of the
// DaemonSet.
export function k8_s_daemon_set_name(val: string) -> attribute::KeyValue {
    return K8_S_DAEMON_SET_NAME_KEY.string(val)
}

// A Kubernetes Job object.
// K8SJobUIDKey is the attribute Key conforming to the "k8s.job.uid"
// semantic conventions. It represents the UID of the Job.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '275ecb36-5aa8-4c2a-9c47-d8bb681b9aff'
export const K8_S_JOB_UID_KEY = ("k8s.job.uid" as attribute::Key)
// K8SJobNameKey is the attribute Key conforming to the "k8s.job.name"
// semantic conventions. It represents the name of the Job.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'opentelemetry'
export const K8_S_JOB_NAME_KEY = ("k8s.job.name" as attribute::Key)

// K8SJobUID returns an attribute KeyValue conforming to the "k8s.job.uid"
// semantic conventions. It represents the UID of the Job.
export function k8_s_job_uid(val: string) -> attribute::KeyValue {
    return K8_S_JOB_UID_KEY.string(val)
}

// K8SJobName returns an attribute KeyValue conforming to the "k8s.job.name"
// semantic conventions. It represents the name of the Job.
export function k8_s_job_name(val: string) -> attribute::KeyValue {
    return K8_S_JOB_NAME_KEY.string(val)
}

// A Kubernetes CronJob object.
// K8SCronJobUIDKey is the attribute Key conforming to the
// "k8s.cronjob.uid" semantic conventions. It represents the UID of the
// CronJob.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '275ecb36-5aa8-4c2a-9c47-d8bb681b9aff'
export const K8_S_CRON_JOB_UID_KEY = ("k8s.cronjob.uid" as attribute::Key)
// K8SCronJobNameKey is the attribute Key conforming to the
// "k8s.cronjob.name" semantic conventions. It represents the name of the
// CronJob.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'opentelemetry'
export const K8_S_CRON_JOB_NAME_KEY = ("k8s.cronjob.name" as attribute::Key)

// K8SCronJobUID returns an attribute KeyValue conforming to the
// "k8s.cronjob.uid" semantic conventions. It represents the UID of the
// CronJob.
export function k8_s_cron_job_uid(val: string) -> attribute::KeyValue {
    return K8_S_CRON_JOB_UID_KEY.string(val)
}

// K8SCronJobName returns an attribute KeyValue conforming to the
// "k8s.cronjob.name" semantic conventions. It represents the name of the
// CronJob.
export function k8_s_cron_job_name(val: string) -> attribute::KeyValue {
    return K8_S_CRON_JOB_NAME_KEY.string(val)
}

// The operating system (OS) on which the process represented by this resource
// is running.
// OSTypeKey is the attribute Key conforming to the "os.type" semantic
// conventions. It represents the operating system type.
//
// Type: Enum
// RequirementLevel: Required
// Stability: stable
export const OS_TYPE_KEY = ("os.type" as attribute::Key)
// OSDescriptionKey is the attribute Key conforming to the "os.description"
// semantic conventions. It represents the human readable (not intended to
// be parsed) OS version information, like e.g. reported by `ver` or
// `lsb_release -a` commands.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'Microsoft Windows [Version 10.0.18363.778]', 'Ubuntu 18.04.1
// LTS'
export const OS_DESCRIPTION_KEY = ("os.description" as attribute::Key)
// OSNameKey is the attribute Key conforming to the "os.name" semantic
// conventions. It represents the human readable operating system name.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'iOS', 'Android', 'Ubuntu'
export const OS_NAME_KEY = ("os.name" as attribute::Key)
// OSVersionKey is the attribute Key conforming to the "os.version"
// semantic conventions. It represents the version string of the operating
// system as defined in [Version
// Attributes](../../resource/semantic_conventions/README.md#version-attributes).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '14.2.1', '18.04.1'
export const OS_VERSION_KEY = ("os.version" as attribute::Key)

// Microsoft Windows
export let os_type_windows = OS_TYPE_KEY.string("windows")
// Linux
export let os_type_linux = OS_TYPE_KEY.string("linux")
// Apple Darwin
export let os_type_darwin = OS_TYPE_KEY.string("darwin")
// FreeBSD
export let os_type_free_bsd = OS_TYPE_KEY.string("freebsd")
// NetBSD
export let os_type_net_bsd = OS_TYPE_KEY.string("netbsd")
// OpenBSD
export let os_type_open_bsd = OS_TYPE_KEY.string("openbsd")
// DragonFly BSD
export let os_type_dragonfly_bsd = OS_TYPE_KEY.string("dragonflybsd")
// HP-UX (Hewlett Packard Unix)
export let os_type_hpux = OS_TYPE_KEY.string("hpux")
// AIX (Advanced Interactive eXecutive)
export let os_type_aix = OS_TYPE_KEY.string("aix")
// SunOS, Oracle Solaris
export let os_type_solaris = OS_TYPE_KEY.string("solaris")
// IBM z/OS
export let os_type_zos = OS_TYPE_KEY.string("z_os")

// OSDescription returns an attribute KeyValue conforming to the
// "os.description" semantic conventions. It represents the human readable (not
// intended to be parsed) OS version information, like e.g. reported by `ver`
// or `lsb_release -a` commands.
export function os_description(val: string) -> attribute::KeyValue {
    return OS_DESCRIPTION_KEY.string(val)
}

// OSName returns an attribute KeyValue conforming to the "os.name" semantic
// conventions. It represents the human readable operating system name.
export function os_name(val: string) -> attribute::KeyValue {
    return OS_NAME_KEY.string(val)
}

// OSVersion returns an attribute KeyValue conforming to the "os.version"
// semantic conventions. It represents the version string of the operating
// system as defined in [Version
// Attributes](../../resource/semantic_conventions/README.md#version-attributes).
export function os_version(val: string) -> attribute::KeyValue {
    return OS_VERSION_KEY.string(val)
}

// An operating system process.
// ProcessPIDKey is the attribute Key conforming to the "process.pid"
// semantic conventions. It represents the process identifier (PID).
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 1234
export const PROCESS_PID_KEY = ("process.pid" as attribute::Key)
// ProcessParentPIDKey is the attribute Key conforming to the
// "process.parent_pid" semantic conventions. It represents the parent
// Process identifier (PID).
//
// Type: int
// RequirementLevel: Optional
// Stability: stable
// Examples: 111
export const PROCESS_PARENT_PID_KEY = ("process.parent_pid" as attribute::Key)
// ProcessExecutableNameKey is the attribute Key conforming to the
// "process.executable.name" semantic conventions. It represents the name
// of the process executable. On Linux based systems, can be set to the
// `Name` in `proc/[pid]/status`. On Windows, can be set to the base name
// of `GetProcessImageFileNameW`.
//
// Type: string
// RequirementLevel: ConditionallyRequired (See alternative attributes
// below.)
// Stability: stable
// Examples: 'otelcol'
export const PROCESS_EXECUTABLE_NAME_KEY = ("process.executable.name" as attribute::Key)
// ProcessExecutablePathKey is the attribute Key conforming to the
// "process.executable.path" semantic conventions. It represents the full
// path to the process executable. On Linux based systems, can be set to
// the target of `proc/[pid]/exe`. On Windows, can be set to the result of
// `GetProcessImageFileNameW`.
//
// Type: string
// RequirementLevel: ConditionallyRequired (See alternative attributes
// below.)
// Stability: stable
// Examples: '/usr/bin/cmd/otelcol'
export const PROCESS_EXECUTABLE_PATH_KEY = ("process.executable.path" as attribute::Key)
// ProcessCommandKey is the attribute Key conforming to the
// "process.command" semantic conventions. It represents the command used
// to launch the process (i.e. the command name). On Linux based systems,
// can be set to the zeroth string in `proc/[pid]/cmdline`. On Windows, can
// be set to the first parameter extracted from `GetCommandLineW`.
//
// Type: string
// RequirementLevel: ConditionallyRequired (See alternative attributes
// below.)
// Stability: stable
// Examples: 'cmd/otelcol'
export const PROCESS_COMMAND_KEY = ("process.command" as attribute::Key)
// ProcessCommandLineKey is the attribute Key conforming to the
// "process.command_line" semantic conventions. It represents the full
// command used to launch the process as a single string representing the
// full command. On Windows, can be set to the result of `GetCommandLineW`.
// Do not set this if you have to assemble it just for monitoring; use
// `process.command_args` instead.
//
// Type: string
// RequirementLevel: ConditionallyRequired (See alternative attributes
// below.)
// Stability: stable
// Examples: 'C:\\cmd\\otecol --config="my directory\\config.yaml"'
export const PROCESS_COMMAND_LINE_KEY = ("process.command_line" as attribute::Key)
// ProcessCommandArgsKey is the attribute Key conforming to the
// "process.command_args" semantic conventions. It represents the all the
// command arguments (including the command/executable itself) as received
// by the process. On Linux-based systems (and some other Unixoid systems
// supporting procfs), can be set according to the list of null-delimited
// strings extracted from `proc/[pid]/cmdline`. For libc-based executables,
// this would be the full argv vector passed to `main`.
//
// Type: string[]
// RequirementLevel: ConditionallyRequired (See alternative attributes
// below.)
// Stability: stable
// Examples: 'cmd/otecol', '--config=config.yaml'
export const PROCESS_COMMAND_ARGS_KEY = ("process.command_args" as attribute::Key)
// ProcessOwnerKey is the attribute Key conforming to the "process.owner"
// semantic conventions. It represents the username of the user that owns
// the process.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'root'
export const PROCESS_OWNER_KEY = ("process.owner" as attribute::Key)

// ProcessPID returns an attribute KeyValue conforming to the "process.pid"
// semantic conventions. It represents the process identifier (PID).
export function process_pid(val: integer) -> attribute::KeyValue {
    return PROCESS_PID_KEY.int(val)
}

// ProcessParentPID returns an attribute KeyValue conforming to the
// "process.parent_pid" semantic conventions. It represents the parent Process
// identifier (PID).
export function process_parent_pid(val: integer) -> attribute::KeyValue {
    return PROCESS_PARENT_PID_KEY.int(val)
}

// ProcessExecutableName returns an attribute KeyValue conforming to the
// "process.executable.name" semantic conventions. It represents the name of
// the process executable. On Linux based systems, can be set to the `Name` in
// `proc/[pid]/status`. On Windows, can be set to the base name of
// `GetProcessImageFileNameW`.
export function process_executable_name(val: string) -> attribute::KeyValue {
    return PROCESS_EXECUTABLE_NAME_KEY.string(val)
}

// ProcessExecutablePath returns an attribute KeyValue conforming to the
// "process.executable.path" semantic conventions. It represents the full path
// to the process executable. On Linux based systems, can be set to the target
// of `proc/[pid]/exe`. On Windows, can be set to the result of
// `GetProcessImageFileNameW`.
export function process_executable_path(val: string) -> attribute::KeyValue {
    return PROCESS_EXECUTABLE_PATH_KEY.string(val)
}

// ProcessCommand returns an attribute KeyValue conforming to the
// "process.command" semantic conventions. It represents the command used to
// launch the process (i.e. the command name). On Linux based systems, can be
// set to the zeroth string in `proc/[pid]/cmdline`. On Windows, can be set to
// the first parameter extracted from `GetCommandLineW`.
export function process_command(val: string) -> attribute::KeyValue {
    return PROCESS_COMMAND_KEY.string(val)
}

// ProcessCommandLine returns an attribute KeyValue conforming to the
// "process.command_line" semantic conventions. It represents the full command
// used to launch the process as a single string representing the full command.
// On Windows, can be set to the result of `GetCommandLineW`. Do not set this
// if you have to assemble it just for monitoring; use `process.command_args`
// instead.
export function process_command_line(val: string) -> attribute::KeyValue {
    return PROCESS_COMMAND_LINE_KEY.string(val)
}

// ProcessCommandArgs returns an attribute KeyValue conforming to the
// "process.command_args" semantic conventions. It represents the all the
// command arguments (including the command/executable itself) as received by
// the process. On Linux-based systems (and some other Unixoid systems
// supporting procfs), can be set according to the list of null-delimited
// strings extracted from `proc/[pid]/cmdline`. For libc-based executables,
// this would be the full argv vector passed to `main`.
export function process_command_args(val: [string]...) -> attribute::KeyValue {
    return PROCESS_COMMAND_ARGS_KEY.string_slice(val)
}

// ProcessOwner returns an attribute KeyValue conforming to the
// "process.owner" semantic conventions. It represents the username of the user
// that owns the process.
export function process_owner(val: string) -> attribute::KeyValue {
    return PROCESS_OWNER_KEY.string(val)
}

// The single (language) runtime instance which is monitored.
// ProcessRuntimeNameKey is the attribute Key conforming to the
// "process.runtime.name" semantic conventions. It represents the name of
// the runtime of this process. For compiled native binaries, this SHOULD
// be the name of the compiler.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'OpenJDK Runtime Environment'
export const PROCESS_RUNTIME_NAME_KEY = ("process.runtime.name" as attribute::Key)
// ProcessRuntimeVersionKey is the attribute Key conforming to the
// "process.runtime.version" semantic conventions. It represents the
// version of the runtime of this process, as returned by the runtime
// without modification.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '14.0.2'
export const PROCESS_RUNTIME_VERSION_KEY = ("process.runtime.version" as attribute::Key)
// ProcessRuntimeDescriptionKey is the attribute Key conforming to the
// "process.runtime.description" semantic conventions. It represents an
// additional description about the runtime of the process, for example a
// specific vendor customization of the runtime environment.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'Eclipse OpenJ9 Eclipse OpenJ9 VM openj9-0.21.0'
export const PROCESS_RUNTIME_DESCRIPTION_KEY = ("process.runtime.description" as attribute::Key)

// ProcessRuntimeName returns an attribute KeyValue conforming to the
// "process.runtime.name" semantic conventions. It represents the name of the
// runtime of this process. For compiled native binaries, this SHOULD be the
// name of the compiler.
export function process_runtime_name(val: string) -> attribute::KeyValue {
    return PROCESS_RUNTIME_NAME_KEY.string(val)
}

// ProcessRuntimeVersion returns an attribute KeyValue conforming to the
// "process.runtime.version" semantic conventions. It represents the version of
// the runtime of this process, as returned by the runtime without
// modification.
export function process_runtime_version(val: string) -> attribute::KeyValue {
    return PROCESS_RUNTIME_VERSION_KEY.string(val)
}

// ProcessRuntimeDescription returns an attribute KeyValue conforming to the
// "process.runtime.description" semantic conventions. It represents an
// additional description about the runtime of the process, for example a
// specific vendor customization of the runtime environment.
export function process_runtime_description(val: string) -> attribute::KeyValue {
    return PROCESS_RUNTIME_DESCRIPTION_KEY.string(val)
}

// A service instance.
// ServiceNameKey is the attribute Key conforming to the "service.name"
// semantic conventions. It represents the logical name of the service.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: 'shoppingcart'
// Note: MUST be the same for all instances of horizontally scaled
// services. If the value was not specified, SDKs MUST fallback to
// `unknown_service:` concatenated with
// [`process.executable.name`](process.md#process), e.g.
// `unknown_service:bash`. If `process.executable.name` is not available,
// the value MUST be set to `unknown_service`.
export const SERVICE_NAME_KEY = ("service.name" as attribute::Key)
// ServiceNamespaceKey is the attribute Key conforming to the
// "service.namespace" semantic conventions. It represents a namespace for
// `service.name`.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'Shop'
// Note: A string value having a meaning that helps to distinguish a group
// of services, for example the team name that owns a group of services.
// `service.name` is expected to be unique within the same namespace. If
// `service.namespace` is not specified in the Resource then `service.name`
// is expected to be unique for all services that have no explicit
// namespace defined (so the empty/unspecified namespace is simply one more
// valid namespace). Zero-length namespace string is assumed equal to
// unspecified namespace.
export const SERVICE_NAMESPACE_KEY = ("service.namespace" as attribute::Key)
// ServiceInstanceIDKey is the attribute Key conforming to the
// "service.instance.id" semantic conventions. It represents the string ID
// of the service instance.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '627cc493-f310-47de-96bd-71410b7dec09'
// Note: MUST be unique for each instance of the same
// `service.namespace,service.name` pair (in other words
// `service.namespace,service.name,service.instance.id` triplet MUST be
// globally unique). The ID helps to distinguish instances of the same
// service that exist at the same time (e.g. instances of a horizontally
// scaled service). It is preferable for the ID to be persistent and stay
// the same for the lifetime of the service instance, however it is
// acceptable that the ID is ephemeral and changes during important
// lifetime events for the service (e.g. service restarts). If the service
// has no inherent unique ID that can be used as the value of this
// attribute it is recommended to generate a random Version 1 or Version 4
// RFC 4122 UUID (services aiming for reproducible UUIDs may also use
// Version 5, see RFC 4122 for more recommendations).
export const SERVICE_INSTANCE_ID_KEY = ("service.instance.id" as attribute::Key)
// ServiceVersionKey is the attribute Key conforming to the
// "service.version" semantic conventions. It represents the version string
// of the service API or implementation.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '2.0.0'
export const SERVICE_VERSION_KEY = ("service.version" as attribute::Key)

// ServiceName returns an attribute KeyValue conforming to the
// "service.name" semantic conventions. It represents the logical name of the
// service.
export function service_name(val: string) -> attribute::KeyValue {
    return SERVICE_NAME_KEY.string(val)
}

// ServiceNamespace returns an attribute KeyValue conforming to the
// "service.namespace" semantic conventions. It represents a namespace for
// `service.name`.
export function service_namespace(val: string) -> attribute::KeyValue {
    return SERVICE_NAMESPACE_KEY.string(val)
}

// ServiceInstanceID returns an attribute KeyValue conforming to the
// "service.instance.id" semantic conventions. It represents the string ID of
// the service instance.
export function service_instance_id(val: string) -> attribute::KeyValue {
    return SERVICE_INSTANCE_ID_KEY.string(val)
}

// ServiceVersion returns an attribute KeyValue conforming to the
// "service.version" semantic conventions. It represents the version string of
// the service API or implementation.
export function service_version(val: string) -> attribute::KeyValue {
    return SERVICE_VERSION_KEY.string(val)
}

// The telemetry SDK used to capture data recorded by the instrumentation
// libraries.
// TelemetrySDKNameKey is the attribute Key conforming to the
// "telemetry.sdk.name" semantic conventions. It represents the name of the
// telemetry SDK as defined above.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'opentelemetry'
export const TELEMETRY_SDK_NAME_KEY = ("telemetry.sdk.name" as attribute::Key)
// TelemetrySDKLanguageKey is the attribute Key conforming to the
// "telemetry.sdk.language" semantic conventions. It represents the
// language of the telemetry SDK.
//
// Type: Enum
// RequirementLevel: Optional
// Stability: stable
export const TELEMETRY_SDK_LANGUAGE_KEY = ("telemetry.sdk.language" as attribute::Key)
// TelemetrySDKVersionKey is the attribute Key conforming to the
// "telemetry.sdk.version" semantic conventions. It represents the version
// string of the telemetry SDK.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '1.2.3'
export const TELEMETRY_SDK_VERSION_KEY = ("telemetry.sdk.version" as attribute::Key)
// TelemetryAutoVersionKey is the attribute Key conforming to the
// "telemetry.auto.version" semantic conventions. It represents the version
// string of the auto instrumentation agent, if used.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '1.2.3'
export const TELEMETRY_AUTO_VERSION_KEY = ("telemetry.auto.version" as attribute::Key)

// cpp
export let telemetry_sdk_language_cpp = TELEMETRY_SDK_LANGUAGE_KEY.string("cpp")
// dotnet
export let telemetry_sdk_language_dotnet = TELEMETRY_SDK_LANGUAGE_KEY.string("dotnet")
// erlang
export let telemetry_sdk_language_erlang = TELEMETRY_SDK_LANGUAGE_KEY.string("erlang")
// go
export let telemetry_sdk_language_go = TELEMETRY_SDK_LANGUAGE_KEY.string("go")
// java
export let telemetry_sdk_language_java = TELEMETRY_SDK_LANGUAGE_KEY.string("java")
// nodejs
export let telemetry_sdk_language_nodejs = TELEMETRY_SDK_LANGUAGE_KEY.string("nodejs")
// php
export let telemetry_sdk_language_php = TELEMETRY_SDK_LANGUAGE_KEY.string("php")
// python
export let telemetry_sdk_language_python = TELEMETRY_SDK_LANGUAGE_KEY.string("python")
// ruby
export let telemetry_sdk_language_ruby = TELEMETRY_SDK_LANGUAGE_KEY.string("ruby")
// webjs
export let telemetry_sdk_language_webjs = TELEMETRY_SDK_LANGUAGE_KEY.string("webjs")
// swift
export let telemetry_sdk_language_swift = TELEMETRY_SDK_LANGUAGE_KEY.string("swift")

// TelemetrySDKName returns an attribute KeyValue conforming to the
// "telemetry.sdk.name" semantic conventions. It represents the name of the
// telemetry SDK as defined above.
export function telemetry_sdk_name(val: string) -> attribute::KeyValue {
    return TELEMETRY_SDK_NAME_KEY.string(val)
}

// TelemetrySDKVersion returns an attribute KeyValue conforming to the
// "telemetry.sdk.version" semantic conventions. It represents the version
// string of the telemetry SDK.
export function telemetry_sdk_version(val: string) -> attribute::KeyValue {
    return TELEMETRY_SDK_VERSION_KEY.string(val)
}

// TelemetryAutoVersion returns an attribute KeyValue conforming to the
// "telemetry.auto.version" semantic conventions. It represents the version
// string of the auto instrumentation agent, if used.
export function telemetry_auto_version(val: string) -> attribute::KeyValue {
    return TELEMETRY_AUTO_VERSION_KEY.string(val)
}

// Resource describing the packaged software running the application code. Web
// engines are typically executed using process.runtime.
// WebEngineNameKey is the attribute Key conforming to the "webengine.name"
// semantic conventions. It represents the name of the web engine.
//
// Type: string
// RequirementLevel: Required
// Stability: stable
// Examples: 'WildFly'
export const WEB_ENGINE_NAME_KEY = ("webengine.name" as attribute::Key)
// WebEngineVersionKey is the attribute Key conforming to the
// "webengine.version" semantic conventions. It represents the version of
// the web engine.
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '21.0.0'
export const WEB_ENGINE_VERSION_KEY = ("webengine.version" as attribute::Key)
// WebEngineDescriptionKey is the attribute Key conforming to the
// "webengine.description" semantic conventions. It represents the
// additional description of the web engine (e.g. detailed version and
// edition information).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'WildFly Full 21.0.0.Final (WildFly Core 13.0.1.Final) -
// 2.2.2.Final'
export const WEB_ENGINE_DESCRIPTION_KEY = ("webengine.description" as attribute::Key)

// WebEngineName returns an attribute KeyValue conforming to the
// "webengine.name" semantic conventions. It represents the name of the web
// engine.
export function web_engine_name(val: string) -> attribute::KeyValue {
    return WEB_ENGINE_NAME_KEY.string(val)
}

// WebEngineVersion returns an attribute KeyValue conforming to the
// "webengine.version" semantic conventions. It represents the version of the
// web engine.
export function web_engine_version(val: string) -> attribute::KeyValue {
    return WEB_ENGINE_VERSION_KEY.string(val)
}

// WebEngineDescription returns an attribute KeyValue conforming to the
// "webengine.description" semantic conventions. It represents the additional
// description of the web engine (e.g. detailed version and edition
// information).
export function web_engine_description(val: string) -> attribute::KeyValue {
    return WEB_ENGINE_DESCRIPTION_KEY.string(val)
}

// Attributes used by non-OTLP exporters to represent OpenTelemetry Scope's
// concepts.
// OtelScopeNameKey is the attribute Key conforming to the
// "otel.scope.name" semantic conventions. It represents the name of the
// instrumentation scope - (`InstrumentationScope.Name` in OTLP).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: 'io.opentelemetry.contrib.mongodb'
export const OTEL_SCOPE_NAME_KEY = ("otel.scope.name" as attribute::Key)
// OtelScopeVersionKey is the attribute Key conforming to the
// "otel.scope.version" semantic conventions. It represents the version of
// the instrumentation scope - (`InstrumentationScope.Version` in OTLP).
//
// Type: string
// RequirementLevel: Optional
// Stability: stable
// Examples: '1.0.0'
export const OTEL_SCOPE_VERSION_KEY = ("otel.scope.version" as attribute::Key)

// OtelScopeName returns an attribute KeyValue conforming to the
// "otel.scope.name" semantic conventions. It represents the name of the
// instrumentation scope - (`InstrumentationScope.Name` in OTLP).
export function otel_scope_name(val: string) -> attribute::KeyValue {
    return OTEL_SCOPE_NAME_KEY.string(val)
}

// OtelScopeVersion returns an attribute KeyValue conforming to the
// "otel.scope.version" semantic conventions. It represents the version of the
// instrumentation scope - (`InstrumentationScope.Version` in OTLP).
export function otel_scope_version(val: string) -> attribute::KeyValue {
    return OTEL_SCOPE_VERSION_KEY.string(val)
}

// Span attributes used by non-OTLP exporters to represent OpenTelemetry
// Scope's concepts.
// OtelLibraryNameKey is the attribute Key conforming to the
// "otel.library.name" semantic conventions. It represents the deprecated,
// use the `otel.scope.name` attribute.
//
// Type: string
// RequirementLevel: Optional
// Stability: deprecated
// Examples: 'io.opentelemetry.contrib.mongodb'
export const OTEL_LIBRARY_NAME_KEY = ("otel.library.name" as attribute::Key)
// OtelLibraryVersionKey is the attribute Key conforming to the
// "otel.library.version" semantic conventions. It represents the
// deprecated, use the `otel.scope.version` attribute.
//
// Type: string
// RequirementLevel: Optional
// Stability: deprecated
// Examples: '1.0.0'
export const OTEL_LIBRARY_VERSION_KEY = ("otel.library.version" as attribute::Key)

// OtelLibraryName returns an attribute KeyValue conforming to the
// "otel.library.name" semantic conventions. It represents the deprecated, use
// the `otel.scope.name` attribute.
export function otel_library_name(val: string) -> attribute::KeyValue {
    return OTEL_LIBRARY_NAME_KEY.string(val)
}

// OtelLibraryVersion returns an attribute KeyValue conforming to the
// "otel.library.version" semantic conventions. It represents the deprecated,
// use the `otel.scope.version` attribute.
export function otel_library_version(val: string) -> attribute::KeyValue {
    return OTEL_LIBRARY_VERSION_KEY.string(val)
}
